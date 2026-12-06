from datetime import datetime, timezone
from typing import Optional
import logging
import io
import os
import xml.etree.ElementTree as ET
import zipfile
from urllib.parse import quote

from fastapi.responses import Response
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi import File, Form, UploadFile
from google.cloud.firestore_v1.base_query import FieldFilter
from pydantic import BaseModel, field_validator

from app.database.firebase import get_firestore_client
from app.dependencies.auth import get_current_user_with_role_session
from app.services.notification_service import (create_submission_notification, create_submission_review_notification,)
from app.services.push_service import (send_submission_push, send_submission_review_push,)
from app.services.task_status_service import recalculate_task_status
from app.integrations.google_drive import (
    GoogleDriveOAuthError,
    upload_drive_file,
    download_drive_file,
    delete_drive_file,
)
logger = logging.getLogger(__name__)
router = APIRouter(prefix="/submissions", tags=["Submissions"])

VALID_REVIEW_STATUSES = ["approved", "revision_required"]
MAX_UPLOAD_SIZE = 25 * 1024 * 1024  # 25 MB
ALLOWED_FILE_TYPES = {
    ".pdf": "application/pdf",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    ".ppt": "application/vnd.ms-powerpoint",
    ".pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation",
    ".xls": "application/vnd.ms-excel",
    ".xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    ".txt": "text/plain",
    ".csv": "text/csv",
    ".zip": "application/zip",
}
FILE_SIGNATURES = {
    ".pdf": [b"%PDF-"],
    ".doc": [b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"],
    ".docx": [b"PK\x03\x04"],
    ".ppt": [b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"],
    ".pptx": [b"PK\x03\x04"],
    ".xls": [b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"],
    ".xlsx": [b"PK\x03\x04"],
    ".zip": [b"PK\x03\x04", b"PK\x05\x06", b"PK\x07\x08"],
}

def validate_file_signature(
    file_content: bytes,
    extension: str
) -> bool:
    """
    Validate file contents against the expected file signature.

    Text-based formats are handled separately because they
    do not have a single reliable magic-byte signature.
    """
    if extension in {".txt", ".csv"}:
        try:
            file_content.decode("utf-8-sig")
            return True
        except UnicodeDecodeError:
            return False

    signatures = FILE_SIGNATURES.get(extension, [])

    return any(
        file_content.startswith(signature)
        for signature in signatures
    )

def validate_office_document(
    file_content: bytes,
    extension: str
) -> bool:
    """
    Check whether an Office document contains the
    required internal ZIP entries.
    """
    required_entries = {
        ".docx": {
            "[Content_Types].xml",
            "_rels/.rels",
            "word/document.xml",
        },
        ".pptx": {
            "[Content_Types].xml",
            "_rels/.rels",
            "ppt/presentation.xml",
        },
        ".xlsx": {
            "[Content_Types].xml",
            "_rels/.rels",
            "xl/workbook.xml",
        },
    }

    required = required_entries.get(extension)

    if required is None:
        return True

    try:
        with zipfile.ZipFile(io.BytesIO(file_content)) as archive:
            entries = set(archive.namelist())

            if not required.issubset(entries):
                return False

            # Ensure the required XML files are readable and valid.
            for entry in required:
                if entry.endswith(".xml"):
                    import xml.etree.ElementTree as ET
                    ET.fromstring(archive.read(entry))

            return True

    except (
        zipfile.BadZipFile,
        KeyError,
        OSError,
        ValueError,
        ET.ParseError,
    ):
        return False

class SubmissionCreate(BaseModel):
    projectID: str
    groupID: str
    taskID: str
    fileName: str
    fileType: str

    @field_validator(
        "projectID",
        "groupID",
        "taskID",
        "fileName",
        "fileType"
    )
    @classmethod
    def validate_required_strings(cls, value):
        value = value.strip()

        if not value:
            raise ValueError("This field cannot be empty.")

        return value


class SubmissionReview(BaseModel):
    status: str
    feedback: Optional[str] = None

    @field_validator("status")
    @classmethod
    def validate_status(cls, value):
        value = value.strip().lower()

        if value not in VALID_REVIEW_STATUSES:
            raise ValueError(
                "Status must be approved or revision_required."
            )

        return value

    @field_validator("feedback")
    @classmethod
    def validate_feedback(cls, value):
        if value is not None:
            value = value.strip()

        return value

def get_db():
    return get_firestore_client()

def get_user_id(current_user: dict) -> str:
    user_id = (
        current_user.get("uid")
        or current_user.get("user_id")
        or current_user.get("sub")
    )

    if not user_id:
        raise HTTPException(
            status_code=401,
            detail="Authenticated user ID not found."
        )

    return user_id


def get_user_role(current_user: dict) -> str:
    return str(current_user.get("role", "")).lower()


def get_submission_or_404(db, submission_id: str):
    doc_ref = db.collection("submissions").document(submission_id)
    doc = doc_ref.get()

    if not doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Submission not found."
        )

    return doc_ref, doc.to_dict()


def get_project_or_404(db, project_id: str):
    doc = db.collection("projects").document(project_id).get()

    if not doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Project not found."
        )

    return doc.to_dict()


def get_group_or_404(db, group_id: str):
    doc = db.collection("groups").document(group_id).get()

    if not doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Group not found."
        )

    return doc.to_dict()


def get_task_or_404(db, task_id: str):
    doc = db.collection("tasks").document(task_id).get()

    if not doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Task not found."
        )

    return doc.to_dict()

def verify_professor_project_access(
    db,
    project_id: str,
    professor_id: str
):
    project = get_project_or_404(db, project_id)

    if project.get("professorID") != professor_id:
        raise HTTPException(
            status_code=403,
            detail="You do not have permission to access this project."
        )

    return project


def verify_group_membership(
    db,
    group_id: str,
    student_id: str
):
    membership = (
        db.collection("group_members")
        .where(filter=FieldFilter("groupID", "==", group_id))
        .where(filter=FieldFilter("studentID", "==", student_id))
        .limit(1)
        .get()
    )

    if not membership:
        raise HTTPException(
            status_code=403,
            detail="You are not a member of this group."
        )


def verify_submission_access(
    db,
    submission: dict,
    current_user: dict
):
    user_id = get_user_id(current_user)
    role = get_user_role(current_user)

    if role == "professor":
        verify_professor_project_access(
            db,
            submission["projectID"],
            user_id
        )

    elif role == "student":
        # Students can only access their own submissions.
        if submission.get("submittedBy") != user_id:
            raise HTTPException(
                status_code=403,
                detail="You can only access your own submissions."
            )

        # Verify that the student still belongs to the group.
        verify_group_membership(
            db,
            submission["groupID"],
            user_id
        )

    else:
        raise HTTPException(
            status_code=403,
            detail="You are not authorized to access submissions."
        )

def format_submission(submission_id: str, data: dict):
    # Read the old misspelled field as a fallback,
    # but always return the corrected submittedAt field.
    submitted_at = data.get(
        "submittedAt",
        data.get("subittedAt")
    )

    return {
        "id": submission_id,
        "driveFileId": data.get("driveFileId"),
        "feedback": data.get("feedback"),
        "fileName": data.get("fileName"),
        "fileType": data.get("fileType"),
        "groupID": data.get("groupID"),
        "projectID": data.get("projectID"),
        "reviewedAt": data.get("reviewedAt"),
        "reviewedBy": data.get("reviewedBy"),
        "status": data.get("status"),
        "submittedAt": submitted_at,
        "submittedBy": data.get("submittedBy"),
        "taskID": data.get("taskID")
    }

def chunked(values: list[str], chunk_size: int = 30):
    """
    Split values into batches for Firestore queries.

    Firestore supports up to 30 comparison values for
    'in' and 'array_contains_any' queries.
    """
    for index in range(0, len(values), chunk_size):
        yield values[index:index + chunk_size]

def get_latest_student_submission(
    db,
    task_id: str,
    student_id: str
):
    docs = (
        db.collection("submissions")
        .where("taskID", "==", task_id)
        .where("submittedBy", "==", student_id)
        .stream()
    )

    submissions = [
        doc.to_dict()
        for doc in docs
    ]

    if not submissions:
        return None

    submissions.sort(
        key=lambda item: item.get("submittedAt")
        or datetime.min.replace(tzinfo=timezone.utc),
        reverse=True
    )

    return submissions[0]

@router.post("/", status_code=201)
def create_submission(
    submission_data: SubmissionCreate,
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_db()

    user_id = get_user_id(current_user)
    role = get_user_role(current_user)

    if role != "student":
        raise HTTPException(
            status_code=403,
            detail="Only students can submit deliverables."
        )

    # Validate project.
    get_project_or_404(db, submission_data.projectID)

    # Validate group and project relationship.
    group = get_group_or_404(
        db,
        submission_data.groupID
    )

    if group.get("projectID") != submission_data.projectID:
        raise HTTPException(
            status_code=400,
            detail="The group does not belong to this project."
        )

    # Validate student membership.
    verify_group_membership(
        db,
        submission_data.groupID,
        user_id
    )

    # Validate task and its relationships.
    task = get_task_or_404(
        db,
        submission_data.taskID
    )

    if (
        task.get("projectID") != submission_data.projectID
        or task.get("groupID") != submission_data.groupID
    ):
    
        raise HTTPException(
            status_code=400,
            detail="The task does not belong to the specified project and group."
        )

    # Only students assigned to the task can submit.
    assigned_students = task.get("assignedTo", [])

    if user_id not in assigned_students:
        raise HTTPException(
            status_code=403,
            detail="You are not assigned to this task."
        )


    # Check the student's latest submission for this task.
    latest_submission = get_latest_student_submission(
        db,
        submission_data.taskID,
        user_id
    )

    if latest_submission:
        latest_status = latest_submission.get("status")

        if latest_status == "pending":
            raise HTTPException(
                status_code=409,
                detail=(
                    "Your previous submission is still pending review."
                )
            )

        if latest_status == "approved":
            raise HTTPException(
                status_code=400,
                detail=(
                    "This task has already been approved. "
                    "No further submission is allowed."
                )
            )

        if latest_status != "revision_required":
            raise HTTPException(
                status_code=400,
                detail="Invalid previous submission status."
            )

    now = datetime.now(timezone.utc)

    submission = {
        "driveFileId": None,
        "feedback": None,
        "fileName": submission_data.fileName,
        "fileType": submission_data.fileType,
        "groupID": submission_data.groupID,
        "projectID": submission_data.projectID,
        "reviewedAt": None,
        "reviewedBy": None,
        "status": "pending",
        "submittedAt": now,
        "submittedBy": user_id,
        "taskID": submission_data.taskID
    }

    doc_ref = db.collection("submissions").document()
    doc_ref.set(submission)

    create_submission_notification(
        db,
        doc_ref.id,
        submission
    )
    send_submission_push(
        db,
        doc_ref.id,
        submission
    )

    recalculate_task_status(
        db,
        submission_data.taskID
    )

    return {
        "message": "Submission created successfully.",
        "submission": format_submission(
            doc_ref.id,
            submission
        )
    }

@router.post("/upload", status_code=201)
async def upload_submission(
    projectID: str = Form(...),
    groupID: str = Form(...),
    taskID: str = Form(...),
    file: UploadFile = File(...),
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_db()

    user_id = get_user_id(current_user)
    role = get_user_role(current_user)

    # Only students can upload deliverables.
    if role != "student":
        raise HTTPException(
            status_code=403,
            detail="Only students can submit deliverables."
        )

    # Validate the filename.
    original_name = file.filename or ""
    file_name = os.path.basename(
        original_name.replace("\\", "/")
    ).strip()

    if not file_name:
        raise HTTPException(
            status_code=400,
            detail="A valid filename is required."
        )

    extension = os.path.splitext(file_name)[1].lower()

    if extension not in ALLOWED_FILE_TYPES:
        raise HTTPException(
            status_code=400,
            detail="This file type is not supported."
        )

    mime_type = ALLOWED_FILE_TYPES[extension]

    # Read the uploaded file with a strict size limit.
    file_content = await file.read(MAX_UPLOAD_SIZE + 1)

    if not file_content:
        raise HTTPException(
            status_code=400,
            detail="The uploaded file is empty."
        )

    if len(file_content) > MAX_UPLOAD_SIZE:
        raise HTTPException(
            status_code=413,
            detail="File size exceeds the 25 MB limit."
        )

    # Validate actual file contents against the declared extension.
    if not validate_file_signature(file_content, extension):
        raise HTTPException(
            status_code=400,
            detail=(
                "The uploaded file content does not match "
                "its declared file type."
            )
        )

    # Validate the internal structure of Office documents.
    if extension in {".docx", ".pptx", ".xlsx"}:
        if not validate_office_document(file_content, extension):
            raise HTTPException(
                status_code=400,
                detail=(
                    "The uploaded Office document is invalid "
                    "or has an incorrect file structure."
                )
            )

    # Validate project.
    get_project_or_404(db, projectID)

    # Validate group and project relationship.
    group = get_group_or_404(db, groupID)

    if group.get("projectID") != projectID:
        raise HTTPException(
            status_code=400,
            detail="The group does not belong to this project."
        )

    # Validate student membership.
    verify_group_membership(
        db,
        groupID,
        user_id
    )

    # Validate task and its relationships.
    task = get_task_or_404(db, taskID)

    if (
        task.get("projectID") != projectID
        or task.get("groupID") != groupID
    ):
        raise HTTPException(
            status_code=400,
            detail=(
                "The task does not belong to "
                "the specified project and group."
            )
        )

    # Only assigned students can submit.
    assigned_students = task.get("assignedTo", [])

    if user_id not in assigned_students:
        raise HTTPException(
            status_code=403,
            detail="You are not assigned to this task."
        )

    # Check the student's latest submission.
    latest_submission = get_latest_student_submission(
        db,
        taskID,
        user_id
    )

    if latest_submission:
        latest_status = latest_submission.get("status")

        if latest_status == "pending":
            raise HTTPException(
                status_code=409,
                detail=(
                    "Your previous submission "
                    "is still pending review."
                )
            )

        if latest_status == "approved":
            raise HTTPException(
                status_code=400,
                detail=(
                    "This task has already been approved. "
                    "No further submission is allowed."
                )
            )

        if latest_status != "revision_required":
            raise HTTPException(
                status_code=400,
                detail="Invalid previous submission status."
            )

    # Upload the actual file to Google Drive.
    try:
        uploaded_file = upload_drive_file(
            io.BytesIO(file_content),
            file_name,
            mime_type,
        )

    except GoogleDriveOAuthError:
        raise HTTPException(
            status_code=503,
            detail="Google Drive upload failed. Please try again."
        ) from None

    # Save submission metadata in Firestore.
    now = datetime.now(timezone.utc)

    submission = {
        "driveFileId": uploaded_file["driveFileId"],
        "feedback": None,
        "fileName": uploaded_file["fileName"],
        "fileType": mime_type,
        "groupID": groupID,
        "projectID": projectID,
        "reviewedAt": None,
        "reviewedBy": None,
        "status": "pending",
        "submittedAt": now,
        "submittedBy": user_id,
        "taskID": taskID,
    }

    doc_ref = db.collection("submissions").document()

    try:
        doc_ref.set(submission)

    except Exception:
        # Prevent an orphaned Drive file if Firestore fails.
        try:
            delete_drive_file(
                uploaded_file["driveFileId"]
            )
        except GoogleDriveOAuthError:
            pass

        raise HTTPException(
            status_code=500,
            detail="Unable to save submission metadata."
        ) from None
    
    create_submission_notification(
        db,
        doc_ref.id,
        submission
    )
    send_submission_push(
        db,
        doc_ref.id,
        submission
    )

    recalculate_task_status(db, taskID)

    return {
        "message": "File uploaded and submission created successfully.",
        "submission": format_submission(
            doc_ref.id,
            submission
        ),
    }

@router.get("/")
def get_submissions(
    projectID: Optional[str] = Query(default=None),
    groupID: Optional[str] = Query(default=None),
    taskID: Optional[str] = Query(default=None),
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_db()
    submissions_ref = db.collection("submissions")

    user_id = get_user_id(current_user)
    role = get_user_role(current_user)

    docs_by_id = {}

    # PROFESSOR: retrieve submissions only from owned projects.
    if role == "professor":
        projects_query = db.collection("projects").where(
            filter=FieldFilter("professorID", "==", user_id)
        )

        owned_project_ids = [
            doc.id for doc in projects_query.stream()
        ]

        if projectID:
            if projectID not in owned_project_ids:
                return {"total": 0, "submissions": []}

            owned_project_ids = [projectID]

        for project_batch in chunked(owned_project_ids):
            query = submissions_ref.where(
                filter=FieldFilter("projectID", "in", project_batch)
            )

            if groupID:
                query = query.where(
                    filter=FieldFilter("groupID", "==", groupID)
                )

            if taskID:
                query = query.where(
                    filter=FieldFilter("taskID", "==", taskID)
                )

            for doc in query.stream():
                docs_by_id[doc.id] = doc

    # STUDENT: retrieve only their own submissions
    # from groups where they currently have membership.
    elif role == "student":
        memberships = db.collection("group_members").where(
            filter=FieldFilter("studentID", "==", user_id)
        ).stream()

        student_group_ids = set()

        for membership in memberships:
            membership_data = membership.to_dict()
            membership_group_id = membership_data.get("groupID")

            if membership_group_id:
                student_group_ids.add(membership_group_id)

        if groupID:
            student_group_ids.intersection_update({groupID})

        if not student_group_ids:
            return {"total": 0, "submissions": []}

        for group_batch in chunked(sorted(student_group_ids)):
            query = submissions_ref.where(
                filter=FieldFilter("submittedBy", "==", user_id)
            ).where(
                filter=FieldFilter("groupID", "in", group_batch)
            )

            if projectID:
                query = query.where(
                    filter=FieldFilter("projectID", "==", projectID)
                )

            if taskID:
                query = query.where(
                    filter=FieldFilter("taskID", "==", taskID)
                )

            for doc in query.stream():
                docs_by_id[doc.id] = doc

    else:
        raise HTTPException(
            status_code=403,
            detail="You are not authorized to access submissions."
        )

    submissions = [
        format_submission(doc.id, doc.to_dict())
        for doc in docs_by_id.values()
    ]

    submissions.sort(
        key=lambda item: item.get("submittedAt")
        or datetime.min.replace(tzinfo=timezone.utc),
        reverse=True
    )

    return {
        "total": len(submissions),
        "submissions": submissions
    }

@router.get("/{submission_id}")
def get_submission(
    submission_id: str,
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_db()

    _, submission = get_submission_or_404(
        db,
        submission_id
    )

    verify_submission_access(
        db,
        submission,
        current_user
    )

    return {
        "submission": format_submission(
            submission_id,
            submission
        )
    }

@router.get("/{submission_id}/download")
def download_submission(
    submission_id: str,
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_db()

    user_id = get_user_id(current_user)
    role = get_user_role(current_user)

    # Only professors can download submissions through this endpoint.
    if role != "professor":
        raise HTTPException(
            status_code=403,
            detail="Only professors can download student submissions."
        )

    # Retrieve the submission from Firestore.
    _, submission = get_submission_or_404(
        db,
        submission_id
    )

    # Verify that the professor owns the associated project.
    verify_professor_project_access(
        db,
        submission["projectID"],
        user_id
    )

    # Retrieve the Drive ID from trusted Firestore metadata.
    drive_file_id = submission.get("driveFileId")

    if not drive_file_id:
        raise HTTPException(
            status_code=409,
            detail="This submission does not have an uploaded file."
        )

    # Retrieve the actual file from Google Drive.
    try:
        drive_file = download_drive_file(drive_file_id)

    except GoogleDriveOAuthError:
        raise HTTPException(
            status_code=503,
            detail="Unable to download the file from Google Drive."
        ) from None

    file_name = drive_file.get("fileName") or "submission"
    mime_type = (
        drive_file.get("mimeType")
        or "application/octet-stream"
    )
    file_content = drive_file.get("content")

    if file_content is None:
        raise HTTPException(
            status_code=502,
            detail="Google Drive returned an empty file response."
        )

    # Return the file as a downloadable response.
    return Response(
        content=file_content,
        media_type=mime_type,
        headers={
            "Content-Disposition": (
                f"attachment; filename*=UTF-8''{quote(file_name)}"
            ),
            "Cache-Control": "private, no-store",
            "X-Content-Type-Options": "nosniff",
        }
    )

@router.patch("/{submission_id}/review")
def review_submission(
    submission_id: str,
    review_data: SubmissionReview,
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_db()

    user_id = get_user_id(current_user)
    role = get_user_role(current_user)

    if role != "professor":
        raise HTTPException(
            status_code=403,
            detail="Only professors can review submissions."
        )

    doc_ref, submission = get_submission_or_404(
        db,
        submission_id
    )

    # Verify that the professor owns the project.
    verify_professor_project_access(
        db,
        submission["projectID"],
        user_id
    )

    if submission.get("status") not in [
        "pending",
        "approved",
        "revision_required",
    ]:
        raise HTTPException(
            status_code=400,
            detail="This submission has an invalid review status."
        )

    if (
        review_data.status == "revision_required"
        and not review_data.feedback
    ):
        raise HTTPException(
            status_code=400,
            detail="Feedback is required when requesting a revision."
        )

    updates = {
        "status": review_data.status,
        "feedback": review_data.feedback,
        "reviewedAt": datetime.now(timezone.utc),
        "reviewedBy": user_id
    }

    doc_ref.update(updates)
    recalculate_task_status(
        db,
        submission["taskID"]
    )

    updated_submission = {
        **submission,
        **updates
    }

    # Create the student's in-app notification and send FCM.
    # Notification delivery must not undo a successful review.
    try:
        review_notification = create_submission_review_notification(
            db,
            submission_id,
            updated_submission
        )

        if review_notification:
            send_submission_review_push(
                db,
                review_notification["recipientID"],
                submission_id,
                review_notification["status"],
                review_notification["taskTitle"],
            )

    except Exception:
        logger.exception(
            "Unable to notify student about submission review | "
            "submission_id=%s",
            submission_id,
        )

    updated_submission = {
        **submission,
        **updates
    }

    return {
        "message": "Submission reviewed successfully.",
        "submission": format_submission(
            submission_id,
            updated_submission
        )
    }

@router.delete("/{submission_id}")
def delete_submission(
    submission_id: str,
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_db()

    user_id = get_user_id(current_user)
    role = get_user_role(current_user)

    # Only students can delete submissions.
    if role != "student":
        raise HTTPException(
            status_code=403,
            detail="Only the submitting student can delete a submission."
        )

    # Retrieve the submission.
    doc_ref, submission = get_submission_or_404(
        db,
        submission_id
    )

    # Verify submission ownership.
    if submission.get("submittedBy") != user_id:
        raise HTTPException(
            status_code=403,
            detail="You can only delete your own submissions."
        )

    # Only pending submissions can be deleted.
    if submission.get("status") != "pending":
        raise HTTPException(
            status_code=400,
            detail="Only pending submissions can be deleted."
        )

    # Retrieve the Drive file ID from trusted Firestore metadata.
    drive_file_id = submission.get("driveFileId")

    # Delete the actual Google Drive file first.
    # If this fails, preserve the Firestore document for retry.
    if drive_file_id:
        try:
            delete_drive_file(drive_file_id)

        except GoogleDriveOAuthError:
            raise HTTPException(
                status_code=503,
                detail=(
                    "Unable to delete the file from Google Drive. "
                    "The submission record was preserved. "
                    "Please try again."
                )
            ) from None

    # Delete the Firestore submission metadata.
    try:
        doc_ref.delete()

    except Exception:
        raise HTTPException(
            status_code=500,
            detail=(
                "The Google Drive file was deleted, but the "
                "submission record could not be removed. "
                "Please retry the deletion."
            )
        ) from None

    # Recalculate the associated task status.
    recalculate_task_status(
        db,
        submission["taskID"]
    )

    return {
        "message": "Submission and uploaded file deleted successfully.",
        "submissionID": submission_id
    }
