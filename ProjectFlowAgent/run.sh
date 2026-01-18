#!/bin/bash
# Quick run script for ProjectFlow Agent
# Uses Claude Code CLI (your subscription)

cd "$(dirname "$0")"

# Run the agent
python3 -m agent.main "$@"
