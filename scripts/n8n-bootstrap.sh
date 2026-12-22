#!/bin/sh
# Import repository-owned credentials/workflows before starting n8n.
# The repository is the source of truth: restarting the container refreshes
# these two workflows. Optional provider credentials are not invented here.

import_file() {
  kind="$1"
  file="$2"
  if [ -f "$file" ]; then
    echo "Importing n8n $kind from $file"
    if ! n8n "import:$kind" --input="$file"; then
      echo "Warning: could not import $file; continuing startup." >&2
    fi
  fi
}

publish_workflow() {
  workflow_id="$1"
  echo "Publishing n8n workflow $workflow_id"
  if ! n8n publish:workflow --id="$workflow_id"; then
    echo "Warning: workflow $workflow_id was imported but could not be published." >&2
    echo "Open n8n, connect any missing provider credential, then publish it manually." >&2
  fi
}

import_file credentials /bootstrap/credentials/google-gemini-api.json
import_file credentials /bootstrap/credentials/gmail-oauth2.json
import_file credentials /bootstrap/credentials/gmail-smtp.json
import_file workflow /bootstrap/workflows/send-email-workflow.json
import_file workflow /bootstrap/workflows/website-workflow.json
publish_workflow TestSendEmail01
publish_workflow ApptAssistant01

echo "Starting n8n..."
exec n8n start
