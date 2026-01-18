"""
Request processor using Claude Code CLI.
Processes agent requests and creates tasks in ProjectFlow.
"""

import json
import logging
import subprocess
import re
from typing import Optional, List, Dict, Any

from .database import ProjectFlowDB, AgentRequest

logger = logging.getLogger(__name__)


PROMPT_TEMPLATE = """You are helping a user break down a task into actionable items for their project management app.

The user's request: {prompt}

{project_context}

Create ONE main task that captures the request, with subtasks breaking it down into actionable steps.

Respond with a JSON object in this exact format:
```json
{{
  "summary": "Brief summary of what you created",
  "title": "Main task title (concise, captures the goal)",
  "notes": "Optional context or details",
  "priority": 0,
  "subtasks": ["Step 1", "Step 2", "Step 3"]
}}
```

Rules:
- Create exactly ONE main task
- Break it down into 5-10 subtasks maximum (focus on the most important steps)
- Keep titles concise but actionable
- Priority: 0=none, 1=low, 2=medium, 3=high
- Respond ONLY with the JSON block, no other text"""


class RequestProcessor:
    """Processes agent requests using Claude Code CLI."""

    def __init__(self, db: ProjectFlowDB):
        """
        Initialize the processor.

        Args:
            db: Database connection
        """
        self.db = db

    def process_request(self, request: AgentRequest) -> tuple[bool, str]:
        """
        Process an agent request.

        Args:
            request: The AgentRequest to process

        Returns:
            Tuple of (success: bool, result_notes: str)
        """
        logger.info(f"Processing request {request.id}: {request.prompt[:50]}...")

        # Mark as processing
        self.db.update_request_status(request.z_pk, 'processing')

        try:
            # Get target project info
            project_context = ""
            target_project_pk = None

            if request.target_project_id:
                target_project_pk = int(request.target_project_id)
                project = self.db.get_project_by_pk(target_project_pk)
                if project:
                    project_context = f"Target project: {project.name}"

                    # Get existing tasks for context
                    tasks = self.db.get_tasks_for_project(target_project_pk)
                    if tasks:
                        task_list = "\n".join(f"  - {t.title}" for t in tasks[:10])
                        project_context += f"\n\nExisting tasks in this project:\n{task_list}"

            if not target_project_pk:
                # Find first agent-accessible project
                projects = self.db.get_agent_accessible_projects()
                if projects:
                    target_project_pk = projects[0].z_pk
                    project_context = f"Target project: {projects[0].name}"
                else:
                    raise ValueError("No agent-accessible projects found")

            # Build prompt
            prompt = PROMPT_TEMPLATE.format(
                prompt=request.prompt,
                project_context=project_context
            )

            # Call Claude Code CLI
            result = self._call_claude_code(prompt)

            # Parse JSON response
            tasks_data = self._parse_response(result)

            # Create tasks
            created_tasks = self._create_tasks(
                tasks_data,
                target_project_pk,
                request.z_pk
            )

            # Build result summary
            summary = tasks_data.get('summary', f"Created {len(created_tasks)} task(s)")

            # Mark as completed
            self.db.update_request_status(
                request.z_pk,
                'completed',
                result_notes=summary
            )

            logger.info(f"Request {request.id} completed: {summary}")
            return True, summary

        except Exception as e:
            error_msg = str(e)
            logger.error(f"Request {request.id} failed: {error_msg}")

            self.db.update_request_status(
                request.z_pk,
                'failed',
                error_message=error_msg
            )

            return False, error_msg

    def _call_claude_code(self, prompt: str) -> str:
        """
        Call Claude Code CLI with the prompt.

        Args:
            prompt: The prompt to send

        Returns:
            Claude's response text
        """
        logger.debug("Calling Claude Code CLI...")

        try:
            # Use claude CLI with --print flag for non-interactive output
            result = subprocess.run(
                ['claude', '--print', '-p', prompt],
                capture_output=True,
                text=True,
                timeout=120  # 2 minute timeout
            )

            if result.returncode != 0:
                raise RuntimeError(f"Claude Code failed: {result.stderr}")

            return result.stdout

        except FileNotFoundError:
            raise RuntimeError(
                "Claude Code CLI not found. Make sure 'claude' is installed and in PATH."
            )
        except subprocess.TimeoutExpired:
            raise RuntimeError("Claude Code timed out after 120 seconds")

    def _parse_response(self, response: str) -> Dict[str, Any]:
        """
        Parse JSON from Claude's response.

        Args:
            response: Raw response text

        Returns:
            Parsed JSON dict with tasks
        """
        # Try to extract JSON from code block
        json_match = re.search(r'```(?:json)?\s*([\s\S]*?)\s*```', response)
        if json_match:
            json_str = json_match.group(1)
        else:
            # Try to find raw JSON
            json_match = re.search(r'\{[\s\S]*\}', response)
            if json_match:
                json_str = json_match.group(0)
            else:
                raise ValueError(f"No JSON found in response: {response[:200]}...")

        try:
            return json.loads(json_str)
        except json.JSONDecodeError as e:
            raise ValueError(f"Invalid JSON: {e}\n{json_str[:200]}...")

    def _create_tasks(self, tasks_data: Dict, project_pk: int,
                      request_pk: int) -> List[int]:
        """
        Create one main task with subtasks from parsed data.

        Args:
            tasks_data: Parsed JSON with task data
            project_pk: Target project primary key
            request_pk: Agent request primary key

        Returns:
            List of created task primary keys
        """
        created = []

        # Create main task
        title = tasks_data.get('title', 'Agent Task')
        task_pk = self.db.create_task(
            project_pk=project_pk,
            title=title,
            notes=tasks_data.get('notes'),
            priority=tasks_data.get('priority', 0),
            agent_request_pk=request_pk
        )
        created.append(task_pk)
        logger.debug(f"Created task: {title} (pk={task_pk})")

        # Create subtasks (limit to 10)
        subtasks = tasks_data.get('subtasks', [])[:10]
        for subtask_title in subtasks:
            subtask_pk = self.db.create_subtask(
                parent_task_pk=task_pk,
                title=subtask_title,
                agent_request_pk=request_pk
            )
            created.append(subtask_pk)
            logger.debug(f"  Created subtask: {subtask_title} (pk={subtask_pk})")

        return created
