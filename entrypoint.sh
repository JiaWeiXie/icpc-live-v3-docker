#!/bin/bash
set -e
: "${JAVA_OPTS:=-Xmx512m -Xms256m}"
exec java $JAVA_OPTS -jar /app/live-v3.jar "$@"
