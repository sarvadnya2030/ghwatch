#!/usr/bin/env bash
# Refreshes repos_auto.txt with the most-starred repos per AI topic. Run weekly.
DIR="$(cd "$(dirname "$0")" && pwd)"; : > "$DIR/repos_auto.txt.new"
for t in llm llm-inference rag ai-agents mcp spring-ai langchain4j vector-database llm-training fine-tuning generative-ai llmops agentic-ai openai-api; do
  gh search repos --topic "$t" --stars ">=1500" --sort stars --limit 40 --json fullName --jq '.[].fullName' 2>/dev/null >> "$DIR/repos_auto.txt.new"
done
sort -u "$DIR/repos_auto.txt.new" > "$DIR/repos_auto.txt"; rm -f "$DIR/repos_auto.txt.new"
