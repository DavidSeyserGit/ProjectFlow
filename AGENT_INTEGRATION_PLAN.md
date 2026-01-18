# ProjectFlow Agent Integration - Implementation Plan

## Overview

Transform ProjectFlow into an AI-augmented productivity tool where a Claude agent can receive high-level requests, break them down, and create actionable tasks - all within a single app interface.

---

## Feature 1: Subtasks

### Purpose
Allow tasks to have child tasks, enabling the agent to break down high-level requests into actionable steps.

### Data Model Changes
**File**: `ProjectFlow.xcdatamodeld`

Add to Task entity:
| Attribute/Relationship | Type | Description |
|------------------------|------|-------------|
| `parentTask` | Relationship → Task | Optional parent (inverse: subtasks) |
| `subtasks` | Relationship → [Task] | To-Many, ordered (inverse: parentTask) |
| `createdByAgent` | Boolean | Flag if agent created this task |

### Files to Modify
1. `ProjectFlow.xcdatamodeld` - Add relationships
2. `TaskViewModel.swift` - Add subtask CRUD methods:
   - `createSubtask(in task:, title:, status:)`
   - `subtasks(for task:) -> [Task]`
   - `moveSubtask(_:, to parent:)`
   - `promoteSubtaskToTask(_:)`
3. `TaskCard.swift` - Show subtask count indicator
4. `TaskEditor.swift` - Add subtasks section with inline add/list

### UI Changes
- TaskCard shows "3 subtasks" badge if has children
- TaskEditor has collapsible subtasks section
- Can create subtasks from within a task
- Subtasks inherit project from parent

### Acceptance Criteria
- [ ] Can create subtask under any task
- [ ] Subtasks display in TaskEditor
- [ ] Completing all subtasks optionally completes parent
- [ ] Deleting parent deletes subtasks (cascade)
- [ ] Agent flag visible but subtle (small icon)

---

## Feature 2: List View

### Purpose
Provide a hierarchical view of tasks that shows parent-child relationships clearly, better for scanning and quick completion.

### New Files
1. `ProjectFlow/Views/List/TaskListView.swift` - Main list view
2. `ProjectFlow/Views/List/TaskListRow.swift` - Individual row with indent support

### Implementation Details

```
TaskListView structure:
├── Filter bar (status, tags, show/hide completed)
├── Task rows (grouped by status or flat)
│   ├── Parent Task Row
│   │   ├── Subtask Row (indented)
│   │   ├── Subtask Row (indented)
│   │   └── Add subtask button
│   └── Parent Task Row
└── Quick add at bottom
```

### TaskListRow Features
- Checkbox for quick completion
- Indent based on depth level
- Priority indicator
- Due date (if set)
- Subtask count
- Expand/collapse for subtasks
- Click to edit, double-click to open detail

### Files to Modify
1. `ViewSwitcher.swift` - Add "List" option
2. `ContentView.swift` - Add List case to ViewMode enum
3. `ProjectDetailView.swift` - Handle list view mode

### Acceptance Criteria
- [ ] List view shows all tasks with hierarchy
- [ ] Proper indentation for subtasks (16pt per level)
- [ ] Can complete tasks with single click
- [ ] Can expand/collapse subtask groups
- [ ] Keyboard navigation (up/down, space to complete)
- [ ] Filter by status works

---

## Feature 3: AgentRequest Entity

### Purpose
Store requests submitted to the agent, track their status, and link to resulting tasks.

### Data Model Changes
**File**: `ProjectFlow.xcdatamodeld`

New entity `AgentRequest`:
| Attribute | Type | Description |
|-----------|------|-------------|
| `id` | UUID | Unique identifier |
| `prompt` | String | The user's request text |
| `status` | String | pending / processing / completed / failed |
| `createdAt` | Date | When submitted |
| `processedAt` | Date? | When agent picked it up |
| `completedAt` | Date? | When agent finished |
| `resultNotes` | String? | Agent's summary of what it did |
| `errorMessage` | String? | Error if failed |

Relationships:
| Relationship | Type | Description |
|--------------|------|-------------|
| `targetProject` | Project? | Optional project to create tasks in |
| `createdTasks` | [Task] | Tasks created by this request |

### New Files
1. `ProjectFlow/ViewModels/AgentRequestViewModel.swift`
   - `submitRequest(prompt:, project:)`
   - `pendingRequests() -> [AgentRequest]`
   - `recentRequests(limit:) -> [AgentRequest]`
   - `cancelRequest(_:)`
   - `retryRequest(_:)`

### Acceptance Criteria
- [ ] Can create new AgentRequest
- [ ] Status updates persist
- [ ] Can link multiple tasks to one request
- [ ] Old requests auto-cleanup after 30 days (optional)

---

## Feature 4: Home Tab

### Purpose
Central dashboard for submitting requests to the agent and seeing overall status.

### New Files
1. `ProjectFlow/Views/Home/HomeView.swift` - Main home view
2. `ProjectFlow/Views/Home/AgentInputCard.swift` - The input prompt area
3. `ProjectFlow/Views/Home/AgentQueueView.swift` - Shows pending/recent requests
4. `ProjectFlow/Views/Home/TodayOverviewCard.swift` - Quick stats

### HomeView Layout
```
┌─────────────────────────────────────────────────────────┐
│  HomeView                                               │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  ┌─────────────────────────────────────────────────┐    │
│  │ AgentInputCard                                  │    │
│  │ [TextEditor for prompt]                         │    │
│  │ [Optional: Project picker] [Send button]        │    │
│  └─────────────────────────────────────────────────┘    │
│                                                         │
│  ┌─────────────────────────────────────────────────┐    │
│  │ AgentQueueView                                  │    │
│  │ - Processing: "Research..." (spinner)           │    │
│  │ - Completed: "Break down..." → 4 tasks          │    │
│  │ - Failed: "Could not..." (retry button)         │    │
│  └─────────────────────────────────────────────────┘    │
│                                                         │
│  ┌──────────────────────┐ ┌──────────────────────┐      │
│  │ TodayOverviewCard    │ │ RecentActivityCard   │      │
│  │ • 5 tasks due today  │ │ • You completed X    │      │
│  │ • 2 overdue          │ │ • Agent created Y    │      │
│  └──────────────────────┘ └──────────────────────┘      │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

### Files to Modify
1. `ContentView.swift` - Add `.home` to SidebarItem enum
2. `SidebarView.swift` - Add Home as first item (above Today's Focus)

### AgentInputCard Features
- Multi-line text input
- Optional project picker (dropdown)
- Character count (if needed)
- Submit with Cmd+Enter
- Clear after submit

### AgentQueueView Features
- Shows last 10 requests
- Status icons: ⏳ pending, 🔄 processing, ✅ completed, ❌ failed
- Click completed → navigate to created task
- Retry button for failed
- Cancel button for pending

### Acceptance Criteria
- [ ] Can submit request from Home
- [ ] Queue shows real-time status
- [ ] Can navigate to results
- [ ] Can retry/cancel requests
- [ ] Today overview shows accurate counts

---

## Feature 5: Agent Service

### Purpose
External Python process that polls ProjectFlow's database, processes requests using Claude Agent SDK, and writes results back.

### Architecture
```
┌─────────────────┐         ┌─────────────────┐
│   ProjectFlow   │ ←────── │  Agent Service  │
│   (SwiftUI)     │ SQLite  │  (Python)       │
│                 │ ──────→ │                 │
└─────────────────┘         └─────────────────┘
                                   │
                                   ↓
                            ┌─────────────────┐
                            │  Claude Agent   │
                            │  SDK            │
                            └─────────────────┘
```

### New Files (in separate directory)
```
ProjectFlowAgent/
├── agent/
│   ├── __init__.py
│   ├── main.py              # Entry point, polling loop
│   ├── database.py          # SQLite access to ProjectFlow DB
│   ├── processor.py         # Request processing logic
│   └── tools/
│       ├── __init__.py
│       ├── projectflow.py   # Tools for creating tasks
│       ├── research.py      # Web research tools
│       └── filesystem.py    # File operations (sandboxed)
├── config.yaml              # Settings (DB path, poll interval)
├── requirements.txt
├── install.sh               # Setup script
└── com.projectflow.agent.plist  # LaunchAgent for auto-start
```

### Database Access (database.py)
Read/write directly to CoreData SQLite file:
- Location: `~/Library/Containers/.../Data/Library/Application Support/ProjectFlow/ProjectFlow.sqlite`
- Must handle SQLite locking carefully
- Only access agent-tagged projects/tasks

### Processor Logic (processor.py)
```python
async def process_request(request: AgentRequest):
    1. Update status to "processing"
    2. Send prompt to Claude with available tools
    3. Claude decides what to do:
       - Create tasks/subtasks
       - Do research and summarize
       - Break down into steps
    4. Write results back to DB
    5. Update status to "completed"
    6. Add resultNotes with summary
```

### Available Tools for Agent
1. **create_task(project_id, title, notes, priority, due_date)**
2. **create_subtask(parent_task_id, title)**
3. **update_task(task_id, ...)**
4. **search_web(query)** - Research capability
5. **read_file(path)** - Sandboxed to allowed directories
6. **list_projects()** - See available projects
7. **list_tasks(project_id)** - See existing tasks

### Security Constraints
- Only access projects with `agentAccessible = true`
- Only access tasks within those projects
- File access sandboxed to ~/Documents/AgentWorkspace
- No delete operations (safety)
- Rate limiting on API calls

### LaunchAgent (macOS auto-start)
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "...">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.projectflow.agent</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/local/bin/python3</string>
        <string>/path/to/agent/main.py</string>
    </array>
    <key>StartInterval</key>
    <integer>900</integer> <!-- 15 minutes -->
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
```

### Acceptance Criteria
- [ ] Agent starts on system boot
- [ ] Polls every 15 minutes (configurable)
- [ ] Processes pending requests
- [ ] Creates tasks/subtasks correctly
- [ ] Handles errors gracefully
- [ ] Logs activity for debugging
- [ ] Respects agent-accessible flag

---

## Implementation Order

### Phase 1: Foundation (ProjectFlow)
1. **Subtasks** - Data model + TaskViewModel + TaskEditor UI
2. **List View** - New view with hierarchy support

### Phase 2: Agent Infrastructure (ProjectFlow)
3. **AgentRequest Entity** - Data model + ViewModel
4. **Home Tab** - Input UI + Queue display
5. **Agent-accessible flag** - Add to Project entity

### Phase 3: Agent Service (Python)
6. **Database access layer** - Read/write SQLite
7. **Basic processor** - Poll + process + write back
8. **Claude integration** - Agent SDK + tools
9. **LaunchAgent setup** - Auto-start on boot

### Phase 4: Polish
10. **Error handling** - Retry logic, user feedback
11. **Activity log** - What agent did and when
12. **Settings** - Poll interval, enabled/disabled

---

## Data Model Summary

### Modified Entities

**Task** (add):
- `parentTask`: Task? (inverse: subtasks)
- `subtasks`: [Task] (inverse: parentTask, ordered)
- `createdByAgent`: Bool (default: false)

**Project** (add):
- `agentAccessible`: Bool (default: false)

### New Entities

**AgentRequest**:
- `id`: UUID
- `prompt`: String
- `status`: String (pending/processing/completed/failed)
- `createdAt`: Date
- `processedAt`: Date?
- `completedAt`: Date?
- `resultNotes`: String?
- `errorMessage`: String?
- `targetProject`: Project?
- `createdTasks`: [Task]

---

## Files Summary

### New Files (ProjectFlow)
- `Views/List/TaskListView.swift`
- `Views/List/TaskListRow.swift`
- `Views/Home/HomeView.swift`
- `Views/Home/AgentInputCard.swift`
- `Views/Home/AgentQueueView.swift`
- `Views/Home/TodayOverviewCard.swift`
- `ViewModels/AgentRequestViewModel.swift`

### Modified Files (ProjectFlow)
- `ProjectFlow.xcdatamodeld` - New entity + relationships
- `TaskViewModel.swift` - Subtask methods
- `TaskCard.swift` - Subtask indicator
- `TaskEditor.swift` - Subtasks section
- `ContentView.swift` - Home sidebar item
- `ViewSwitcher.swift` - List view option
- `ProjectDetailView.swift` - List view case

### New Files (Agent)
- `ProjectFlowAgent/` directory with full Python project

---

## Timeline Estimate

| Phase | Features | Scope |
|-------|----------|-------|
| Phase 1 | Subtasks + List View | Core data work, 2 new views |
| Phase 2 | AgentRequest + Home Tab | New entity, 4 new views |
| Phase 3 | Agent Service | Full Python project |
| Phase 4 | Polish | Error handling, settings |

---

## Open Questions

1. **Subtask completion** - When all subtasks done, auto-complete parent?
2. **Agent polling** - 15 min default, should it be configurable in-app?
3. **Request history** - How long to keep? Auto-delete after 30 days?
4. **Multiple agents** - Ever need more than one? (Probably not initially)
5. **Offline handling** - What if agent can't reach Claude API?

---

## Ready to Build?

Start with Phase 1: Subtasks feature, since it's the foundation for agent output.
