import logging
from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from google.cloud.firestore_v1.base_query import FieldFilter
from pydantic import BaseModel, Field, field_validator

from app.database.firebase import get_firestore_client
from app.dependencies.auth import (get_current_user_with_role_session, require_professor,)
from app.services.calendar_sync_service import (sync_resource_calendar_events, delete_resource_calendar_events,)
from app.services.notification_service import (create_milestone_notifications,)
from app.services.push_service import (send_milestone_created_push,)
logger = logging.getLogger(__name__)
router = APIRouter(prefix="/milestones", tags=["Milestones"])

class MilestoneCreate(BaseModel):
    projectID: str
    groupID: list[str] = Field(min_length=1)
    title: str = Field(min_length=1)
    description: str = Field(min_length=1)
    sequence: int = Field(ge=1)
    startDate: datetime
    dueDate: datetime
    status: str = "pending"

    @field_validator("groupID")
    @classmethod
    def validate_group_ids(cls, value):
        if not value:
            raise ValueError("At least one group must be assigned.")

        if len(value) != len(set(value)):
            raise ValueError("Duplicate group IDs are not allowed.")

        return value

    @field_validator("title", "description", "projectID", "status")
    @classmethod
    def validate_non_empty_strings(cls, value):
        if not value.strip():
            raise ValueError("This field cannot be empty.")

        return value.strip()


class MilestoneUpdate(BaseModel):
    groupID: Optional[list[str]] = Field(default=None, min_length=1)
    title: Optional[str] = None
    description: Optional[str] = None
    sequence: Optional[int] = Field(default=None, ge=1)
    startDate: Optional[datetime] = None
    dueDate: Optional[datetime] = None
    status: Optional[str] = None

    @field_validator("groupID")
    @classmethod
    def validate_group_ids(cls, value):
        if value is not None and len(value) != len(set(value)):
            raise ValueError("Duplicate group IDs are not allowed.")
        return value

    @field_validator("title", "description", "status")
    @classmethod
    def validate_non_empty_strings(cls, value):
        if value is not None and not value.strip():
            raise ValueError("This field cannot be empty.")
        return value.strip() if value is not None else value

def get_milestone_or_404(db, milestone_id: str):
    doc = db.collection("milestones").document(milestone_id).get()

    if not doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Milestone not found."
        )

    return doc.to_dict()


def get_project_or_404(db, project_id: str):
    doc = db.collection("projects").document(project_id).get()

    if not doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Project not found."
        )

    return doc.to_dict()


def verify_project_ownership(db, project_id: str, professor_id: str):
    project = get_project_or_404(db, project_id)

    if project.get("professorID") != professor_id:
        raise HTTPException(
            status_code=403,
            detail="You do not have permission to manage this project."
        )

    return project


def verify_groups_belong_to_project(
    db,
    group_ids: list[str],
    project_id: str,
    professor_id: str
):
    for group_id in group_ids:
        group_doc = db.collection("groups").document(group_id).get()

        if not group_doc.exists:
            raise HTTPException(
                status_code=404,
                detail=f"Group '{group_id}' not found."
            )

        group = group_doc.to_dict()

        if group.get("projectID") != project_id:
            raise HTTPException(
                status_code=400,
                detail=f"Group '{group_id}' does not belong to this project."
            )

        if group.get("professorID") != professor_id:
            raise HTTPException(
                status_code=403,
                detail=f"You do not have permission to assign group '{group_id}'."
            )


def verify_student_milestone_access(
    db,
    milestone: dict,
    student_id: str
):
    assigned_group_ids = milestone.get("groupID", [])

    for group_id in assigned_group_ids:
        membership = (
            db.collection("group_members")
            .where(filter=FieldFilter("groupID", "==", group_id))
            .where(filter=FieldFilter("studentID", "==", student_id))
            .limit(1)
            .get()
        )

        if membership:
            return

    raise HTTPException(
        status_code=403,
        detail="You do not have access to this milestone."
    )


def format_milestone(doc):
    data = doc.to_dict()
    data["id"] = doc.id
    return data

def get_milestone_student_uids(db, group_ids):
    """Get unique student UIDs across all groups assigned to a milestone."""
    student_uids = set()

    for group_id in group_ids:
        membership_docs = (
            db.collection("group_members")
            .where(filter=FieldFilter("groupID", "==", group_id))
            .stream()
        )

        for membership_doc in membership_docs:
            membership = membership_doc.to_dict()
            student_id = membership.get("studentID")

            if student_id:
                student_uids.add(student_id)

    return list(student_uids)

def chunked(values: list[str], chunk_size: int = 30):
    """
    Split values into batches for Firestore queries.

    Firestore supports up to 30 comparison values for
    'in' and 'array_contains_any' queries.
    """
    for index in range(0, len(values), chunk_size):
        yield values[index:index + chunk_size]

def sync_milestone_calendar_safely(db, milestone_id, milestone):
    """Synchronize milestone events without interrupting milestone operations."""
    try:
        student_uids = get_milestone_student_uids(
            db,
            milestone.get("groupID", []),
        )

        sync_resource_calendar_events(
            resource_type="milestone",
            resource_id=milestone_id,
            student_uids=student_uids,
            title=milestone.get("title", "Untitled Milestone"),
            description=milestone.get("description", ""),
            due_date=milestone.get("dueDate"),
            metadata={
                "Project ID": milestone.get("projectID"),
                "Sequence": milestone.get("sequence"),
                "Start Date": milestone.get("startDate"),
            },
        )

    except Exception:
        logger.exception(
            "Unable to synchronize Google Calendar for milestone %s.",
            milestone_id,
        )


def delete_milestone_calendar_safely(milestone_id):
    """Delete milestone events without interrupting milestone deletion."""
    try:
        delete_resource_calendar_events(
            resource_type="milestone",
            resource_id=milestone_id,
        )

    except Exception:
        logger.exception(
            "Unable to delete Google Calendar events for milestone %s.",
            milestone_id,
        )

@router.post("/", status_code=201)
def create_milestone(
    milestone_data: MilestoneCreate,
    current_user: dict = Depends(require_professor)
):
    db = get_firestore_client()

    professor_id = current_user["uid"]

    # Verify project ownership
    verify_project_ownership(
        db,
        milestone_data.projectID,
        professor_id
    )

    # Verify all assigned groups
    verify_groups_belong_to_project(
        db,
        milestone_data.groupID,
        milestone_data.projectID,
        professor_id
    )

    # Validate date range
    if milestone_data.startDate > milestone_data.dueDate:
        raise HTTPException(
            status_code=400,
            detail="The start date cannot be later than the due date."
        )

    now = datetime.now(timezone.utc)

    milestone = {
        "createdAt": now,
        "createdBy": professor_id,
        "description": milestone_data.description,
        "dueDate": milestone_data.dueDate,
        "groupID": milestone_data.groupID,
        "projectID": milestone_data.projectID,
        "sequence": milestone_data.sequence,
        "startDate": milestone_data.startDate,
        "status": milestone_data.status,
        "title": milestone_data.title,
        "updatedAt": now,
    }

    doc_ref = db.collection("milestones").document()
    doc_ref.set(milestone)

    # Resolve only students belonging to the assigned groups.
    try:
        student_uids = get_milestone_student_uids(
            db,
            milestone_data.groupID,
        )
    except Exception:
        logger.exception(
            "Unable to resolve milestone recipients | milestone_id=%s",
            doc_ref.id,
        )
        student_uids = []

    if student_uids:
        # Create in-app notifications.
        try:
            create_milestone_notifications(
                db,
                doc_ref.id,
                milestone,
                student_uids,
            )
        except Exception:
            logger.exception(
                "Unable to create milestone notifications | milestone_id=%s",
                doc_ref.id,
            )

        # Send FCM notifications independently of in-app notification creation.
        try:
            send_milestone_created_push(
                db,
                doc_ref.id,
                milestone,
                student_uids,
            )
        except Exception:
            logger.exception(
                "Unable to send milestone FCM | milestone_id=%s",
                doc_ref.id,
            )

    sync_milestone_calendar_safely(
        db=db,
        milestone_id=doc_ref.id,
        milestone=milestone,
    )

    return {
        "message": "Milestone created successfully.",
        "milestoneID": doc_ref.id,
        "milestone": {
            **milestone,
            "id": doc_ref.id
        }
    }

@router.get("/")
def get_milestones(
    projectID: Optional[str] = None,
    groupID: Optional[str] = None,
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_firestore_client()
    milestones_ref = db.collection("milestones")
    docs_by_id = {}

    # PROFESSOR: retrieve only milestones belonging to the professor's projects.
    if current_user["role"] == "professor":
        projects_query = db.collection("projects").where(
            filter=FieldFilter("professorID", "==", current_user["uid"])
        )

        owned_project_ids = [
            doc.id for doc in projects_query.stream()
        ]

        # Apply the optional project filter without exposing another professor's data.
        if projectID:
            if projectID not in owned_project_ids:
                return {"total": 0, "milestones": []}

            owned_project_ids = [projectID]

        for project_batch in chunked(owned_project_ids):
            query = milestones_ref.where(
                filter=FieldFilter("projectID", "in", project_batch)
            )

            if groupID:
                query = query.where(
                    filter=FieldFilter("groupID", "array_contains", groupID)
                )

            for doc in query.stream():
                docs_by_id[doc.id] = doc

    # STUDENT: retrieve milestones only for groups the student belongs to.
    elif current_user["role"] == "student":
        memberships = db.collection("group_members").where(
            filter=FieldFilter("studentID", "==", current_user["uid"])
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
            return {"total": 0, "milestones": []}

        for group_batch in chunked(sorted(student_group_ids)):
            query = milestones_ref.where(
                filter=FieldFilter(
                    "groupID",
                    "array_contains_any",
                    group_batch
                )
            )

            if projectID:
                query = query.where(
                    filter=FieldFilter("projectID", "==", projectID)
                )

            for doc in query.stream():
                docs_by_id[doc.id] = doc

    else:
        raise HTTPException(
            status_code=403,
            detail="User role is not authorized."
        )

    results = [
        format_milestone(doc)
        for doc in docs_by_id.values()
    ]

    results.sort(
        key=lambda item: item.get("sequence", 0)
    )

    return {
        "total": len(results),
        "milestones": results
    }

@router.get("/{milestone_id}")
def get_milestone(
    milestone_id: str,
    current_user: dict = Depends(get_current_user_with_role_session)
):
    db = get_firestore_client()

    milestone_doc = (
        db.collection("milestones")
        .document(milestone_id)
        .get()
    )

    if not milestone_doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Milestone not found."
        )

    milestone = milestone_doc.to_dict()

    if current_user["role"] == "professor":
        verify_project_ownership(
            db,
            milestone["projectID"],
            current_user["uid"]
        )

    elif current_user["role"] == "student":
        verify_student_milestone_access(
            db,
            milestone,
            current_user["uid"]
        )

    return format_milestone(milestone_doc)

@router.put("/{milestone_id}")
def update_milestone(
    milestone_id: str,
    update_data: MilestoneUpdate,
    current_user: dict = Depends(require_professor)
):
    db = get_firestore_client()

    milestone_ref = db.collection("milestones").document(milestone_id)
    milestone_doc = milestone_ref.get()

    if not milestone_doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Milestone not found."
        )

    existing = milestone_doc.to_dict()

    professor_id = current_user["uid"]

    # Verify ownership of the parent project
    verify_project_ownership(
        db,
        existing["projectID"],
        professor_id
    )

    updates = update_data.model_dump(exclude_unset=True)

    if not updates:
        raise HTTPException(
            status_code=400,
            detail="No update fields provided."
        )

    # Validate group assignments if provided
    new_group_ids = updates.get(
        "groupID",
        existing.get("groupID", [])
    )

    verify_groups_belong_to_project(
        db,
        new_group_ids,
        existing["projectID"],
        professor_id
    )

    # Validate combined date values
    new_start_date = updates.get(
        "startDate",
        existing["startDate"]
    )

    new_due_date = updates.get(
        "dueDate",
        existing["dueDate"]
    )

    if new_start_date > new_due_date:
        raise HTTPException(
            status_code=400,
            detail="The start date cannot be later than the due date."
        )

    # Backend controls the update timestamp.
    # It is independent of startDate and dueDate.
    updates["updatedAt"] = datetime.now(timezone.utc)

    milestone_ref.update(updates)

    updated_milestone_data = {
        **existing,
        **updates,
    }

    sync_milestone_calendar_safely(
        db=db,
        milestone_id=milestone_id,
        milestone=updated_milestone_data,
    )

    updated_doc = milestone_ref.get()

    return {
        "message": "Milestone updated successfully.",
        "milestone": format_milestone(updated_doc)
    }

@router.delete("/{milestone_id}")
def delete_milestone(
    milestone_id: str,
    current_user: dict = Depends(require_professor)
):
    db = get_firestore_client()

    milestone_ref = db.collection("milestones").document(milestone_id)
    milestone_doc = milestone_ref.get()

    if not milestone_doc.exists:
        raise HTTPException(
            status_code=404,
            detail="Milestone not found."
        )

    milestone = milestone_doc.to_dict()

    verify_project_ownership(
        db,
        milestone["projectID"],
        current_user["uid"]
    )

    milestone_ref.delete()
    delete_milestone_calendar_safely(milestone_id)

    return {
        "message": "Milestone deleted successfully.",
        "milestoneID": milestone_id
    }
