"""
Database access layer for ProjectFlow Core Data SQLite database.
Handles reading/writing AgentRequests, Tasks, and Projects.
"""

import sqlite3
import uuid
from datetime import datetime
from pathlib import Path
from typing import Optional, List, Dict, Any
from dataclasses import dataclass
from contextlib import contextmanager


# Core Data SQLite location (sandboxed app)
DEFAULT_DB_PATH = Path.home() / "Library/Containers/com.projectflow.app/Data/Library/Application Support/ProjectFlow/ProjectFlow.sqlite"

# Alternative: non-sandboxed location
ALT_DB_PATH = Path.home() / "Library/Application Support/ProjectFlow/ProjectFlow.sqlite"


@dataclass
class AgentRequest:
    """Represents an agent request from the database."""
    id: str
    prompt: str
    status: str
    created_at: datetime
    processed_at: Optional[datetime]
    completed_at: Optional[datetime]
    result_notes: Optional[str]
    error_message: Optional[str]
    target_project_id: Optional[str]
    z_pk: int  # Core Data primary key


@dataclass
class Project:
    """Represents a project from the database."""
    id: str
    name: str
    color: Optional[str]
    agent_accessible: bool
    z_pk: int


@dataclass
class Task:
    """Represents a task from the database."""
    id: str
    title: str
    notes: Optional[str]
    status: str
    priority: int
    order: int
    project_pk: int
    parent_task_pk: Optional[int]
    z_pk: int


class ProjectFlowDB:
    """Database interface for ProjectFlow Core Data SQLite."""

    def __init__(self, db_path: Optional[Path] = None):
        """Initialize with database path."""
        if db_path:
            self.db_path = Path(db_path)
        elif DEFAULT_DB_PATH.exists():
            self.db_path = DEFAULT_DB_PATH
        elif ALT_DB_PATH.exists():
            self.db_path = ALT_DB_PATH
        else:
            raise FileNotFoundError(
                f"ProjectFlow database not found at:\n"
                f"  {DEFAULT_DB_PATH}\n"
                f"  {ALT_DB_PATH}\n"
                "Make sure ProjectFlow has been run at least once."
            )

    @contextmanager
    def connection(self):
        """Context manager for database connections."""
        conn = sqlite3.connect(self.db_path, timeout=30)
        conn.row_factory = sqlite3.Row
        try:
            yield conn
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

    # ==================== Agent Requests ====================

    def get_pending_requests(self) -> List[AgentRequest]:
        """Get all pending agent requests."""
        with self.connection() as conn:
            cursor = conn.execute("""
                SELECT Z_PK, ZID, ZPROMPT, ZSTATUS, ZCREATEDAT, ZPROCESSEDAT,
                       ZCOMPLETEDAT, ZRESULTNOTES, ZERRORMESSAGE, ZTARGETPROJECT
                FROM ZAGENTREQUEST
                WHERE ZSTATUS = 'pending'
                ORDER BY ZCREATEDAT ASC
            """)

            requests = []
            for row in cursor.fetchall():
                requests.append(AgentRequest(
                    z_pk=row['Z_PK'],
                    id=self._blob_to_uuid(row['ZID']),
                    prompt=row['ZPROMPT'],
                    status=row['ZSTATUS'],
                    created_at=self._timestamp_to_datetime(row['ZCREATEDAT']),
                    processed_at=self._timestamp_to_datetime(row['ZPROCESSEDAT']),
                    completed_at=self._timestamp_to_datetime(row['ZCOMPLETEDAT']),
                    result_notes=row['ZRESULTNOTES'],
                    error_message=row['ZERRORMESSAGE'],
                    target_project_id=row['ZTARGETPROJECT'],
                ))
            return requests

    def update_request_status(self, request_pk: int, status: str,
                               result_notes: Optional[str] = None,
                               error_message: Optional[str] = None):
        """Update the status of an agent request."""
        with self.connection() as conn:
            now = self._datetime_to_timestamp(datetime.now())

            if status == 'processing':
                conn.execute("""
                    UPDATE ZAGENTREQUEST
                    SET ZSTATUS = ?, ZPROCESSEDAT = ?
                    WHERE Z_PK = ?
                """, (status, now, request_pk))
            elif status in ('completed', 'failed'):
                conn.execute("""
                    UPDATE ZAGENTREQUEST
                    SET ZSTATUS = ?, ZCOMPLETEDAT = ?, ZRESULTNOTES = ?, ZERRORMESSAGE = ?
                    WHERE Z_PK = ?
                """, (status, now, result_notes, error_message, request_pk))
            else:
                conn.execute("""
                    UPDATE ZAGENTREQUEST SET ZSTATUS = ? WHERE Z_PK = ?
                """, (status, request_pk))

    # ==================== Projects ====================

    def get_agent_accessible_projects(self) -> List[Project]:
        """Get all projects marked as agent accessible."""
        with self.connection() as conn:
            cursor = conn.execute("""
                SELECT Z_PK, ZID, ZNAME, ZCOLOR, ZAGENTACCESSIBLE
                FROM ZPROJECT
                WHERE ZAGENTACCESSIBLE = 1
            """)

            projects = []
            for row in cursor.fetchall():
                projects.append(Project(
                    z_pk=row['Z_PK'],
                    id=self._blob_to_uuid(row['ZID']),
                    name=row['ZNAME'],
                    color=row['ZCOLOR'],
                    agent_accessible=bool(row['ZAGENTACCESSIBLE']),
                ))
            return projects

    def get_project_by_pk(self, pk: int) -> Optional[Project]:
        """Get a project by its primary key."""
        with self.connection() as conn:
            cursor = conn.execute("""
                SELECT Z_PK, ZID, ZNAME, ZCOLOR, ZAGENTACCESSIBLE
                FROM ZPROJECT
                WHERE Z_PK = ?
            """, (pk,))

            row = cursor.fetchone()
            if row:
                return Project(
                    z_pk=row['Z_PK'],
                    id=self._blob_to_uuid(row['ZID']),
                    name=row['ZNAME'],
                    color=row['ZCOLOR'],
                    agent_accessible=bool(row['ZAGENTACCESSIBLE']),
                )
            return None

    def get_all_projects(self) -> List[Project]:
        """Get all projects."""
        with self.connection() as conn:
            cursor = conn.execute("""
                SELECT Z_PK, ZID, ZNAME, ZCOLOR, ZAGENTACCESSIBLE
                FROM ZPROJECT
                ORDER BY ZORDER ASC
            """)

            projects = []
            for row in cursor.fetchall():
                projects.append(Project(
                    z_pk=row['Z_PK'],
                    id=self._blob_to_uuid(row['ZID']),
                    name=row['ZNAME'],
                    color=row['ZCOLOR'],
                    agent_accessible=bool(row['ZAGENTACCESSIBLE']),
                ))
            return projects

    # ==================== Tasks ====================

    def get_tasks_for_project(self, project_pk: int) -> List[Task]:
        """Get all tasks for a project."""
        with self.connection() as conn:
            cursor = conn.execute("""
                SELECT Z_PK, ZID, ZTITLE, ZNOTES, ZSTATUS, ZPRIORITY, ZORDER,
                       ZPROJECT, ZPARENTTASK
                FROM ZTASK
                WHERE ZPROJECT = ?
                ORDER BY ZORDER ASC
            """, (project_pk,))

            tasks = []
            for row in cursor.fetchall():
                tasks.append(Task(
                    z_pk=row['Z_PK'],
                    id=self._blob_to_uuid(row['ZID']),
                    title=row['ZTITLE'],
                    notes=row['ZNOTES'],
                    status=row['ZSTATUS'] or 'todo',
                    priority=row['ZPRIORITY'] or 0,
                    order=row['ZORDER'] or 0,
                    project_pk=row['ZPROJECT'],
                    parent_task_pk=row['ZPARENTTASK'],
                ))
            return tasks

    def create_task(self, project_pk: int, title: str,
                    notes: Optional[str] = None,
                    status: str = 'todo',
                    priority: int = 0,
                    parent_task_pk: Optional[int] = None,
                    agent_request_pk: Optional[int] = None) -> int:
        """Create a new task and return its primary key."""
        with self.connection() as conn:
            # Get next order value
            cursor = conn.execute("""
                SELECT COALESCE(MAX(ZORDER), -1) + 1 FROM ZTASK WHERE ZPROJECT = ?
            """, (project_pk,))
            next_order = cursor.fetchone()[0]

            # Get Z_ENT for Task entity
            cursor = conn.execute("""
                SELECT Z_ENT FROM Z_PRIMARYKEY WHERE Z_NAME = 'Task'
            """)
            z_ent = cursor.fetchone()[0]

            # Generate UUID
            task_id = uuid.uuid4()

            # Insert task
            cursor = conn.execute("""
                INSERT INTO ZTASK (
                    Z_ENT, Z_OPT, ZID, ZTITLE, ZNOTES, ZSTATUS, ZPRIORITY,
                    ZORDER, ZPROJECT, ZPARENTTASK, ZCREATEDBYAGENT, ZAGENTREQUEST
                ) VALUES (?, 1, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?)
            """, (z_ent, self._uuid_to_blob(task_id), title, notes, status,
                  priority, next_order, project_pk, parent_task_pk, agent_request_pk))

            task_pk = cursor.lastrowid

            # Update Z_PRIMARYKEY
            conn.execute("""
                UPDATE Z_PRIMARYKEY SET Z_MAX = Z_MAX + 1 WHERE Z_NAME = 'Task'
            """)

            return task_pk

    def create_subtask(self, parent_task_pk: int, title: str,
                       status: str = 'todo',
                       agent_request_pk: Optional[int] = None) -> int:
        """Create a subtask under a parent task."""
        with self.connection() as conn:
            # Get parent task's project
            cursor = conn.execute("""
                SELECT ZPROJECT FROM ZTASK WHERE Z_PK = ?
            """, (parent_task_pk,))
            row = cursor.fetchone()
            if not row:
                raise ValueError(f"Parent task {parent_task_pk} not found")

            project_pk = row[0]

        return self.create_task(
            project_pk=project_pk,
            title=title,
            status=status,
            parent_task_pk=parent_task_pk,
            agent_request_pk=agent_request_pk
        )

    # ==================== Utility Methods ====================

    def _blob_to_uuid(self, blob: bytes) -> str:
        """Convert Core Data UUID blob to string."""
        if blob is None:
            return None
        if isinstance(blob, str):
            return blob
        # Core Data stores UUIDs as 16-byte blobs
        return str(uuid.UUID(bytes=blob))

    def _uuid_to_blob(self, u: uuid.UUID) -> bytes:
        """Convert UUID to Core Data blob format."""
        return u.bytes

    def _timestamp_to_datetime(self, timestamp: float) -> Optional[datetime]:
        """Convert Core Data timestamp to datetime."""
        if timestamp is None:
            return None
        # Core Data uses NSDate reference date (Jan 1, 2001)
        # Add seconds since 2001 to get Unix timestamp
        reference_date = datetime(2001, 1, 1)
        return datetime.fromtimestamp(reference_date.timestamp() + timestamp)

    def _datetime_to_timestamp(self, dt: datetime) -> float:
        """Convert datetime to Core Data timestamp."""
        reference_date = datetime(2001, 1, 1)
        return dt.timestamp() - reference_date.timestamp()


# Test the database connection
if __name__ == "__main__":
    try:
        db = ProjectFlowDB()
        print(f"Connected to: {db.db_path}")

        print("\n=== Agent Accessible Projects ===")
        projects = db.get_agent_accessible_projects()
        for p in projects:
            print(f"  - {p.name} (pk={p.z_pk})")

        print("\n=== Pending Requests ===")
        requests = db.get_pending_requests()
        for r in requests:
            print(f"  - {r.prompt[:50]}... (status={r.status})")

        if not requests:
            print("  (none)")

    except FileNotFoundError as e:
        print(f"Error: {e}")
