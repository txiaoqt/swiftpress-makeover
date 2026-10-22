"""Identity checks only; a matching path is never writer-finality evidence."""
from uuid import UUID


def managed_preview_matches(
    path: object, file_id: UUID, submission_id: UUID | None = None,
    attempt_id: UUID | None = None,
) -> bool:
    if not isinstance(path, str):
        return False
    parts = path.split("/")
    if len(parts) != 5 or parts[:2] != ["validation-previews", "registered"]:
        return False
    if parts[3] != str(file_id) or not parts[4].endswith(".pdf"):
        return False
    try:
        submission = UUID(parts[2])
        attempt = UUID(parts[4][:-4])
    except ValueError:
        return False
    return (
        str(submission) == parts[2] and str(attempt) + ".pdf" == parts[4]
        and attempt.version == 4
        and (submission_id is None or submission == submission_id)
        and (attempt_id is None or attempt == attempt_id)
    )
