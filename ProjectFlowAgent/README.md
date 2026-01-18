# ProjectFlow Agent

A background service that processes agent requests from ProjectFlow using your Claude Code subscription.

## Setup

1. **Make sure Claude Code is installed:**
   ```bash
   claude --version
   ```

2. **Run the agent:**
   ```bash
   cd ProjectFlowAgent

   # Process pending requests once
   python3 -m agent.main

   # Run as daemon (continuous polling)
   python3 -m agent.main --daemon

   # Poll every 30 seconds
   python3 -m agent.main --daemon --interval 30
   ```

## How It Works

1. **User submits a request** in ProjectFlow's Agent Home tab
2. **Request is stored** in Core Data with status "pending"
3. **Agent polls** the database for pending requests
4. **Claude Code processes** the request and returns JSON with tasks
5. **Agent creates tasks** in the target project
6. **ProjectFlow shows** the completed request with created tasks

## Usage

```bash
# Quick run
./run.sh

# Or with Python directly
python3 -m agent.main              # Process once
python3 -m agent.main --daemon     # Run continuously
python3 -m agent.main -v           # Verbose logging
```

## Running as a Launch Agent (Auto-start)

To run the agent automatically on login:

1. **Create the LaunchAgent plist:**
   ```bash
   cat > ~/Library/LaunchAgents/com.projectflow.agent.plist << 'EOF'
   <?xml version="1.0" encoding="UTF-8"?>
   <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
   <plist version="1.0">
   <dict>
       <key>Label</key>
       <string>com.projectflow.agent</string>
       <key>ProgramArguments</key>
       <array>
           <string>/usr/bin/python3</string>
           <string>-m</string>
           <string>agent.main</string>
           <string>--daemon</string>
           <string>--interval</string>
           <string>60</string>
       </array>
       <key>WorkingDirectory</key>
       <string>/Users/YOUR_USERNAME/Desktop/ProjectFlow/ProjectFlowAgent</string>
       <key>RunAtLoad</key>
       <true/>
       <key>KeepAlive</key>
       <true/>
       <key>StandardOutPath</key>
       <string>/tmp/projectflow-agent.log</string>
       <key>StandardErrorPath</key>
       <string>/tmp/projectflow-agent-error.log</string>
   </dict>
   </plist>
   EOF
   ```

2. **Update the WorkingDirectory path** in the plist file

3. **Load the agent:**
   ```bash
   launchctl load ~/Library/LaunchAgents/com.projectflow.agent.plist
   ```

4. **Check status:**
   ```bash
   launchctl list | grep projectflow
   ```

5. **Stop the agent:**
   ```bash
   launchctl unload ~/Library/LaunchAgents/com.projectflow.agent.plist
   ```

## Logs

Logs are written to:
- `~/.projectflow-agent.log` - Main log file
- `/tmp/projectflow-agent.log` - Stdout (if using LaunchAgent)

## Troubleshooting

**Claude Code not found:**
Make sure `claude` is in your PATH:
```bash
which claude
```

**Database not found:**
Make sure ProjectFlow has been run at least once to create the database.

**No agent-accessible projects:**
In ProjectFlow, right-click a project and select "Enable Agent Access".
