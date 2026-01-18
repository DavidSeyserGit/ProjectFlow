#!/usr/bin/env python3
"""
ProjectFlow Agent Service

A background service that polls for agent requests and processes them using Claude.

Usage:
    python -m agent.main              # Run once (process pending requests)
    python -m agent.main --daemon     # Run as daemon (continuous polling)
    python -m agent.main --interval 60  # Poll every 60 seconds
"""

import argparse
import logging
import os
import subprocess
import sys
import time
from pathlib import Path

from .database import ProjectFlowDB
from .processor import RequestProcessor


# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s',
    handlers=[
        logging.StreamHandler(),
        logging.FileHandler(Path.home() / '.projectflow-agent.log')
    ]
)
logger = logging.getLogger(__name__)


def process_pending_requests(db: ProjectFlowDB, processor: RequestProcessor) -> int:
    """
    Process all pending requests.

    Returns:
        Number of requests processed
    """
    requests = db.get_pending_requests()

    if not requests:
        logger.debug("No pending requests")
        return 0

    logger.info(f"Found {len(requests)} pending request(s)")

    processed = 0
    for request in requests:
        try:
            success, result = processor.process_request(request)
            if success:
                logger.info(f"Request {request.id} completed: {result[:100]}...")
            else:
                logger.error(f"Request {request.id} failed: {result}")
            processed += 1
        except Exception as e:
            logger.exception(f"Error processing request {request.id}: {e}")

    return processed


def run_daemon(db: ProjectFlowDB, processor: RequestProcessor, interval: int = 60):
    """
    Run the agent as a daemon, polling for requests.

    Args:
        db: Database connection
        processor: Request processor
        interval: Polling interval in seconds
    """
    logger.info(f"Starting ProjectFlow Agent daemon (polling every {interval}s)")
    logger.info(f"Database: {db.db_path}")

    while True:
        try:
            processed = process_pending_requests(db, processor)
            if processed > 0:
                logger.info(f"Processed {processed} request(s)")
        except Exception as e:
            logger.exception(f"Error in polling loop: {e}")

        time.sleep(interval)


def main():
    """Main entry point."""
    parser = argparse.ArgumentParser(
        description="ProjectFlow Agent Service",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
    python -m agent.main                    # Process pending requests once
    python -m agent.main --daemon           # Run continuously
    python -m agent.main --daemon --interval 30  # Poll every 30 seconds

Environment Variables:
    ANTHROPIC_API_KEY   Your Anthropic API key (required)
    PROJECTFLOW_DB      Path to ProjectFlow database (optional)
        """
    )

    parser.add_argument(
        '--daemon', '-d',
        action='store_true',
        help='Run as daemon (continuous polling)'
    )

    parser.add_argument(
        '--interval', '-i',
        type=int,
        default=300,
        help='Polling interval in seconds (default: 300 = 5 minutes)'
    )

    parser.add_argument(
        '--db-path',
        type=str,
        help='Path to ProjectFlow SQLite database'
    )

    parser.add_argument(
        '--verbose', '-v',
        action='store_true',
        help='Enable verbose logging'
    )

    args = parser.parse_args()

    # Set logging level
    if args.verbose:
        logging.getLogger().setLevel(logging.DEBUG)

    # Check that claude CLI is available
    try:
        result = subprocess.run(['claude', '--version'], capture_output=True, text=True, timeout=10)
        if result.returncode != 0:
            raise FileNotFoundError()
        logger.info(f"Using Claude Code: {result.stdout.strip()}")
    except (FileNotFoundError, subprocess.TimeoutExpired):
        logger.error("Claude Code CLI not found")
        print("\nError: Claude Code CLI not found.")
        print("Make sure 'claude' is installed and in your PATH.")
        print("Install with: npm install -g @anthropic-ai/claude-code")
        sys.exit(1)

    # Initialize database
    try:
        db_path = Path(args.db_path) if args.db_path else None
        db = ProjectFlowDB(db_path)
        logger.info(f"Connected to database: {db.db_path}")
    except FileNotFoundError as e:
        logger.error(str(e))
        print(f"\nError: {e}")
        print("\nMake sure ProjectFlow has been run at least once to create the database.")
        sys.exit(1)

    # Initialize processor
    processor = RequestProcessor(db)

    # Run
    if args.daemon:
        run_daemon(db, processor, args.interval)
    else:
        processed = process_pending_requests(db, processor)
        if processed == 0:
            print("No pending requests to process.")
        else:
            print(f"Processed {processed} request(s).")


if __name__ == "__main__":
    main()
