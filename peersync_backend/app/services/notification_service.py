from datetime import datetime, timedelta, timezone

from google.api_core.exceptions import AlreadyExists
from google.cloud.firestore_v1.base_query import FieldFilter


EMAIL_DIGEST_COLLECTION = "email_digests"
EMAIL_DIGEST_INTERVAL_HOURS = 72


def _ensure_email_digest_cycle(db, recipient_id: str, now: datetime):
    """
    Start a recipient's 72-hour digest window if one is not active.
    Existing tracking documents are preserved.
    """

    if not recipient_id:
        return

    digest_ref = (
        db.collection(EMAIL_DIGEST_COLLECTION)
        .document(recipient_id)
    )

    try:
        digest_ref.create({
            "recipientUID": recipient_id,
            "periodStartedAt": now,
            "nextDigestAt": now + timedelta(
                hours=EMAIL_DIGEST_INTERVAL_HOURS
            ),
            "status": "collecting",
            "createdAt": now,
            "updatedAt": now
        })
    except AlreadyExists:
        # An active 72-hour collection period already exists.
        return


def create_task_assignment_notifications(
    db,
    task_id: str,
    assigned_to: list[str],
    task_title: str
):
    """
    Create one notification for each newly assigned student.
    Start a digest cycle for each recipient.
    """

    if not assigned_to:
        return 0

    notifications = db.collection("notifications")
    batch = db.batch()

    now = datetime.now(timezone.utc)
    created_count = 0
    recipient_ids = set(assigned_to)

    for recipient_id in recipient_ids:
        if not recipient_id:
            continue

        doc_ref = notifications.document()

        notification = {
            "Title": "New task assigned",
            "createdAt": now,
            "description": (
                f"You have been assigned a new task: {task_title}."
            ),
            "isRead": False,
            "recipientID": recipient_id,
            "relatedCollections": "tasks",
            "relatedDocumentID": task_id,
            "type": "task_assigned"
        }

        batch.set(doc_ref, notification)
        created_count += 1

    if created_count:
        batch.commit()

        for recipient_id in recipient_ids:
            _ensure_email_digest_cycle(db, recipient_id, now)

    return created_count


def create_submission_notification(
    db,
    submission_id: str,
    submission: dict,
):
    """
    Notify the Professor who owns the project when a Student
    submits a deliverable.
    """

    project_id = submission.get("projectID")
    student_id = submission.get("submittedBy")
    task_id = submission.get("taskID")
    group_id = submission.get("groupID")

    if not project_id or not student_id or not task_id:
        return 0

    # Retrieve the project to identify its Professor.
    project_doc = (
        db.collection("projects")
        .document(project_id)
        .get()
    )

    if not project_doc.exists:
        return 0

    project = project_doc.to_dict() or {}
    professor_id = project.get("professorID")

    if not professor_id:
        return 0

    # Retrieve the Student's display name.
    student_doc = (
        db.collection("users")
        .document(student_id)
        .get()
    )

    student_data = (
        student_doc.to_dict() or {}
        if student_doc.exists
        else {}
    )

    student_name = (
        student_data.get("displayName")
        or "A student"
    )

    # Retrieve the task and project names.
    task_doc = (
        db.collection("tasks")
        .document(task_id)
        .get()
    )

    task_data = (
        task_doc.to_dict() or {}
        if task_doc.exists
        else {}
    )

    task_title = task_data.get("title") or "a task"
    project_title = project.get("title") or "a project"

    # Retrieve the group name.
    group_doc = (
        db.collection("groups")
        .document(group_id)
        .get()
    ) if group_id else None

    group_data = (
        group_doc.to_dict() or {}
        if group_doc and group_doc.exists
        else {}
    )

    group_name = group_data.get("groupName") or "a group"

    file_name = submission.get("fileName") or "a deliverable"

    now = datetime.now(timezone.utc)

    notification = {
        "Title": "New student submission",
        "createdAt": now,
        "description": (
            f"{student_name} submitted {file_name} "
            f"for task '{task_title}' "
            f"under {group_name} "
            f"in project '{project_title}'."
        ),
        "isRead": False,
        "recipientID": professor_id,
        "relatedCollections": "submissions",
        "relatedDocumentID": submission_id,
        "type": "submission_created",
    }

    db.collection("notifications").document().set(notification)

    _ensure_email_digest_cycle(db, professor_id, now)

    return 1


def create_submission_review_notification(
    db,
    submission_id: str,
    submission: dict,
):
    """
    Notify the submitting student when a professor reviews
    their submission.
    """

    student_id = submission.get("submittedBy")
    task_id = submission.get("taskID")
    status = submission.get("status")

    if not student_id or not task_id:
        return None

    task_doc = (
        db.collection("tasks")
        .document(task_id)
        .get()
    )

    task_data = (
        task_doc.to_dict() or {}
        if task_doc.exists
        else {}
    )

    task_title = task_data.get("title") or "your task"

    if status == "approved":
        title = "Submission approved"
        description = (
            f"Your submission for '{task_title}' "
            "has been approved by your professor."
        )

    elif status == "revision_required":
        title = "Revision requested"
        feedback = submission.get("feedback") or ""

        description = (
            f"Your submission for '{task_title}' "
            "requires revision."
        )

        if feedback:
            description += f" Professor's feedback: {feedback}"

    else:
        return None

    now = datetime.now(timezone.utc)

    notification = {
        "Title": title,
        "createdAt": now,
        "description": description,
        "isRead": False,
        "recipientID": student_id,
        "relatedCollections": "submissions",
        "relatedDocumentID": submission_id,
        "type": "submission_reviewed",
    }

    db.collection("notifications").document().set(notification)

    _ensure_email_digest_cycle(db, student_id, now)

    return {
        "recipientID": student_id,
        "taskTitle": task_title,
        "status": status,
    }

def create_milestone_notifications(
    db,
    milestone_id: str,
    milestone: dict,
    student_uids: list[str],
):
    """
    Create an in-app notification for each student assigned
    to a newly created milestone.
    """

    recipient_ids = {
        student_id
        for student_id in student_uids
        if student_id
    }

    if not recipient_ids:
        return 0

    now = datetime.now(timezone.utc)
    notifications = db.collection("notifications")
    operations = []

    milestone_title = (
        milestone.get("title") or "a new milestone"
    )

    due_date = milestone.get("dueDate")
    due_date_text = (
        due_date.strftime("%B %d, %Y")
        if hasattr(due_date, "strftime")
        else str(due_date or "not specified")
    )

    for recipient_id in recipient_ids:
        doc_ref = notifications.document()

        notification = {
            "Title": "New milestone added",
            "createdAt": now,
            "description": (
                f"Your professor added a new milestone: "
                f"'{milestone_title}'. "
                f"Due date: {due_date_text}."
            ),
            "isRead": False,
            "recipientID": recipient_id,
            "relatedCollections": "milestones",
            "relatedDocumentID": milestone_id,
            "type": "milestone_created",
        }

        operations.append(("set", doc_ref, notification))

    _commit_notification_operations(db, operations)

    for recipient_id in recipient_ids:
        _ensure_email_digest_cycle(db, recipient_id, now)

    return len(operations)

def _get_announcement_recipient_ids(
    db,
    announcement: dict
) -> set[str]:
    """
    Get all student UIDs currently eligible to receive
    an announcement notification.
    """

    project_id = announcement.get("projectID")
    target_type = announcement.get("targetType")

    if target_type == "project":
        groups = (
            db.collection("groups")
            .where(
                filter=FieldFilter(
                    "projectID", "==", project_id
                )
            )
            .stream()
        )

        group_ids = [group.id for group in groups]

    elif target_type == "group":
        group_ids = announcement.get("groupID") or []

    else:
        return set()

    recipient_ids = set()

    for group_id in group_ids:
        memberships = (
            db.collection("group_members")
            .where(
                filter=FieldFilter(
                    "groupID", "==", group_id
                )
            )
            .stream()
        )

        for membership in memberships:
            student_id = membership.to_dict().get("studentID")

            if student_id:
                recipient_ids.add(student_id)

    return recipient_ids


def _commit_notification_operations(db, operations):
    """
    Commit notification writes/deletes in batches of
    no more than 450 operations.

    Each operation is:
        ("set", document_reference, data)
        ("update", document_reference, data)
        ("delete", document_reference, None)
    """

    batch_size = 450
    committed_count = 0

    for start in range(0, len(operations), batch_size):
        batch = db.batch()

        current_operations = operations[
            start:start + batch_size
        ]

        for action, doc_ref, data in current_operations:
            if action == "set":
                batch.set(doc_ref, data)

            elif action == "update":
                batch.update(doc_ref, data)

            elif action == "delete":
                batch.delete(doc_ref)

        batch.commit()
        committed_count += len(current_operations)

    return committed_count


def create_announcement_notifications(
    db,
    announcement_id: str,
    announcement: dict
):
    """
    Create one notification for every student eligible
    to view the newly published announcement.
    Start a digest cycle for each recipient.
    """

    recipient_ids = _get_announcement_recipient_ids(
        db,
        announcement
    )

    notifications = db.collection("notifications")
    now = datetime.now(timezone.utc)

    operations = []

    for recipient_id in recipient_ids:
        doc_ref = notifications.document()

        notification = {
            "Title": "New announcement",
            "createdAt": now,
            "description": (
                f"A new announcement has been published: "
                f"{announcement.get('title', '')}. "
                f"{announcement.get('content', '')}"
            ),
            "isRead": False,
            "recipientID": recipient_id,
            "relatedCollections": "announcements",
            "relatedDocumentID": announcement_id,
            "type": "announcement_created"
        }

        operations.append(
            ("set", doc_ref, notification)
        )

    _commit_notification_operations(db, operations)

    for recipient_id in recipient_ids:
        _ensure_email_digest_cycle(db, recipient_id, now)

    return len(operations)


def sync_announcement_notifications(
    db,
    announcement_id: str,
    updated_announcement: dict
):
    """
    Synchronize announcement notifications with the
    announcement's current eligible recipients.

    - Retain and update notifications for existing recipients.
    - Create notifications for newly eligible recipients.
    - Delete notifications for recipients no longer eligible.
    - Preserve isRead for existing recipients.
    """

    notifications = db.collection("notifications")

    current_recipients = _get_announcement_recipient_ids(
        db,
        updated_announcement
    )

    existing_docs = (
        notifications
        .where(
            filter=FieldFilter(
                "relatedDocumentID", "==", announcement_id
            )
        )
        .stream()
    )

    existing_by_recipient = {}
    operations = []

    for doc in existing_docs:
        data = doc.to_dict()

        if data.get("relatedCollections") != "announcements":
            continue

        recipient_id = data.get("recipientID")

        if not recipient_id:
            continue

        existing_by_recipient[recipient_id] = doc

    now = datetime.now(timezone.utc)

    for recipient_id, doc in existing_by_recipient.items():

        if recipient_id not in current_recipients:
            operations.append(
                ("delete", doc.reference, None)
            )

        else:
            operations.append(
                (
                    "update",
                    doc.reference,
                    {
                        "Title": "Announcement updated",
                        "description": (
                            f"The announcement "
                            f"'{updated_announcement.get('title', '')}' "
                            f"has been updated. "
                            f"{updated_announcement.get('content', '')}"
                        ),
                        "type": "announcement_updated"
                    }
                )
            )

    newly_eligible_recipients = set()

    for recipient_id in current_recipients:
        if recipient_id in existing_by_recipient:
            continue

        newly_eligible_recipients.add(recipient_id)

        doc_ref = notifications.document()

        notification = {
            "Title": "New announcement",
            "createdAt": now,
            "description": (
                f"A new announcement has been published: "
                f"{updated_announcement.get('title', '')}. "
                f"{updated_announcement.get('content', '')}"
            ),
            "isRead": False,
            "recipientID": recipient_id,
            "relatedCollections": "announcements",
            "relatedDocumentID": announcement_id,
            "type": "announcement_created"
        }

        operations.append(
            ("set", doc_ref, notification)
        )

    _commit_notification_operations(db, operations)

    for recipient_id in newly_eligible_recipients:
        _ensure_email_digest_cycle(db, recipient_id, now)

    return {
        "eligibleRecipients": len(current_recipients),
        "notificationOperations": len(operations)
    }


def delete_announcement_notifications(
    db,
    announcement_id: str
):
    """
    Delete all notifications associated with one announcement.
    Does not affect task or submission notifications.
    """

    notifications = db.collection("notifications")

    docs = (
        notifications
        .where(
            filter=FieldFilter(
                "relatedDocumentID", "==", announcement_id
            )
        )
        .stream()
    )

    operations = [
        ("delete", doc.reference, None)
        for doc in docs
        if doc.to_dict().get("relatedCollections") == "announcements"
    ]

    deleted_count = _commit_notification_operations(
        db,
        operations
    )

    return deleted_count