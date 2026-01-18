"""
ProjectFlow tools for the Claude agent.
These tools allow the agent to interact with ProjectFlow's database.
"""

from typing import Optional, List
from ..database import ProjectFlowDB


class ProjectFlowTools:
    """Tools for interacting with ProjectFlow."""

    def __init__(self, db: ProjectFlowDB, request_pk: Optional[int] = None):
        """
        Initialize with database connection.

        Args:
            db: ProjectFlowDB instance
            request_pk: The agent request PK (to link created tasks)
        """
        self.db = db
        self.request_pk = request_pk
        self._target_project_pk: Optional[int] = None

    def set_target_project(self, project_pk: int):
        """Set the target project for task creation."""
        self._target_project_pk = project_pk

    # ==================== Tool Definitions ====================

    def list_projects(self) -> str:
        """
        List all projects the agent can access.

        Returns a formatted list of projects with their names and IDs.
        """
        projects = self.db.get_agent_accessible_projects()

        if not projects:
            return "No projects are currently accessible to the agent. Ask the user to enable agent access on a project."

        lines = ["Available projects:"]
        for p in projects:
            lines.append(f"  - {p.name} (pk={p.z_pk})")

        return "\n".join(lines)

    def list_tasks(self, project_pk: int) -> str:
        """
        List all tasks in a project.

        Args:
            project_pk: The project's primary key

        Returns a formatted list of tasks.
        """
        project = self.db.get_project_by_pk(project_pk)
        if not project:
            return f"Project with pk={project_pk} not found."

        if not project.agent_accessible:
            return f"Project '{project.name}' is not accessible to the agent."

        tasks = self.db.get_tasks_for_project(project_pk)

        if not tasks:
            return f"No tasks in project '{project.name}'."

        # Separate root tasks and subtasks
        root_tasks = [t for t in tasks if t.parent_task_pk is None]
        subtasks_by_parent = {}
        for t in tasks:
            if t.parent_task_pk:
                subtasks_by_parent.setdefault(t.parent_task_pk, []).append(t)

        lines = [f"Tasks in '{project.name}':"]
        for task in root_tasks:
            status_icon = "✓" if task.status == "done" else "○" if task.status == "todo" else "→"
            lines.append(f"  {status_icon} {task.title} (pk={task.z_pk}, status={task.status})")

            # Show subtasks
            for subtask in subtasks_by_parent.get(task.z_pk, []):
                status_icon = "✓" if subtask.status == "done" else "○"
                lines.append(f"      {status_icon} {subtask.title} (pk={subtask.z_pk})")

        return "\n".join(lines)

    def create_task(self, title: str,
                    project_pk: Optional[int] = None,
                    notes: Optional[str] = None,
                    priority: int = 0) -> str:
        """
        Create a new task in a project.

        Args:
            title: The task title
            project_pk: The project's primary key (uses target project if not specified)
            notes: Optional notes for the task
            priority: Priority level (0=none, 1=low, 2=medium, 3=high)

        Returns confirmation message with the new task's ID.
        """
        # Use target project if not specified
        if project_pk is None:
            project_pk = self._target_project_pk

        if project_pk is None:
            return "Error: No project specified. Use list_projects() to see available projects, then specify project_pk."

        # Verify project is accessible
        project = self.db.get_project_by_pk(project_pk)
        if not project:
            return f"Error: Project with pk={project_pk} not found."

        if not project.agent_accessible:
            return f"Error: Project '{project.name}' is not accessible to the agent."

        # Create the task
        task_pk = self.db.create_task(
            project_pk=project_pk,
            title=title,
            notes=notes,
            priority=priority,
            agent_request_pk=self.request_pk
        )

        return f"Created task '{title}' in project '{project.name}' (task_pk={task_pk})"

    def create_subtask(self, parent_task_pk: int, title: str) -> str:
        """
        Create a subtask under an existing task.

        Args:
            parent_task_pk: The parent task's primary key
            title: The subtask title

        Returns confirmation message.
        """
        try:
            subtask_pk = self.db.create_subtask(
                parent_task_pk=parent_task_pk,
                title=title,
                agent_request_pk=self.request_pk
            )
            return f"Created subtask '{title}' under task pk={parent_task_pk} (subtask_pk={subtask_pk})"
        except ValueError as e:
            return f"Error: {e}"

    def create_task_with_subtasks(self, title: str,
                                   subtasks: List[str],
                                   project_pk: Optional[int] = None,
                                   notes: Optional[str] = None) -> str:
        """
        Create a task with multiple subtasks at once.

        Args:
            title: The main task title
            subtasks: List of subtask titles
            project_pk: The project's primary key (uses target project if not specified)
            notes: Optional notes for the main task

        Returns confirmation message.
        """
        # Create main task
        result = self.create_task(title, project_pk, notes)
        if result.startswith("Error"):
            return result

        # Extract task_pk from result
        import re
        match = re.search(r'task_pk=(\d+)', result)
        if not match:
            return result

        task_pk = int(match.group(1))

        # Create subtasks
        created = []
        for subtask_title in subtasks:
            sub_result = self.create_subtask(task_pk, subtask_title)
            created.append(subtask_title)

        return f"Created task '{title}' with {len(created)} subtasks:\n" + "\n".join(f"  - {s}" for s in created)


# Tool definitions for Claude Agent SDK
TOOL_DEFINITIONS = [
    {
        "name": "list_projects",
        "description": "List all projects the agent can access. Returns project names and their primary keys (pk) which are needed for other operations.",
        "input_schema": {
            "type": "object",
            "properties": {},
            "required": []
        }
    },
    {
        "name": "list_tasks",
        "description": "List all tasks in a specific project. Shows task titles, status, and primary keys.",
        "input_schema": {
            "type": "object",
            "properties": {
                "project_pk": {
                    "type": "integer",
                    "description": "The project's primary key (get from list_projects)"
                }
            },
            "required": ["project_pk"]
        }
    },
    {
        "name": "create_task",
        "description": "Create a new task in a project. If no project_pk is specified, uses the target project from the request.",
        "input_schema": {
            "type": "object",
            "properties": {
                "title": {
                    "type": "string",
                    "description": "The task title"
                },
                "project_pk": {
                    "type": "integer",
                    "description": "The project's primary key (optional if target project is set)"
                },
                "notes": {
                    "type": "string",
                    "description": "Optional notes/description for the task"
                },
                "priority": {
                    "type": "integer",
                    "description": "Priority: 0=none, 1=low, 2=medium, 3=high",
                    "enum": [0, 1, 2, 3]
                }
            },
            "required": ["title"]
        }
    },
    {
        "name": "create_subtask",
        "description": "Create a subtask under an existing task.",
        "input_schema": {
            "type": "object",
            "properties": {
                "parent_task_pk": {
                    "type": "integer",
                    "description": "The parent task's primary key"
                },
                "title": {
                    "type": "string",
                    "description": "The subtask title"
                }
            },
            "required": ["parent_task_pk", "title"]
        }
    },
    {
        "name": "create_task_with_subtasks",
        "description": "Create a task with multiple subtasks at once. Useful for breaking down complex tasks.",
        "input_schema": {
            "type": "object",
            "properties": {
                "title": {
                    "type": "string",
                    "description": "The main task title"
                },
                "subtasks": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": "List of subtask titles"
                },
                "project_pk": {
                    "type": "integer",
                    "description": "The project's primary key (optional)"
                },
                "notes": {
                    "type": "string",
                    "description": "Optional notes for the main task"
                }
            },
            "required": ["title", "subtasks"]
        }
    }
]
