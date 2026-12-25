#!/usr/bin/env bash
# Delega uma tarefa ao Claude rodando via Claude Code headless, num worktree isolado.
# Uso: ./orquestracao/delegar.sh orquestracao/tarefas/T-001.md
# Requer: Claude Code autenticado (/login ou ANTHROPIC_API_KEY no ambiente, nunca no repo).
# Rode DENTRO do repo do app.
# Opcionais: TEST_CMD="npm test"  WORKER_MODEL=claude-opus-5-6  MAX_TURNS=40
set -euo pipefail

TASK_FILE="${1:?uso: delegar.sh <arquivo-da-tarefa.md>}"
WORKER_MODEL="${WORKER_MODEL:-claude-opus-5-6}"
MAX_TURNS="${MAX_TURNS:-40}"
TEST_CMD="${TEST_CMD:-}"

ROOT="$(git rev-parse --show-toplevel)"
NAME="$(basename "$TASK_FILE" .md)"
BRANCH="worker/$NAME"
WT="$ROOT/../worktrees/$(basename "$ROOT")-$NAME"
OUT="$ROOT/orquestracao/tarefas/$NAME.resultado.json"

# 1 worktree + branch por tarefa: descartar = apagar o worktree, sem risco pro main.
git -C "$ROOT" worktree add -b "$BRANCH" "$WT" HEAD

PROMPT="$(cat "$TASK_FILE")

Regras do worker:
- Mexa SOMENTE nos arquivos permitidos na tarefa.
- Ao terminar, responda com um JSON: {\"feito\":[...],\"nao_feito\":[...],\"duvidas\":[...]}.
- Se algo estiver ambíguo, liste em \"duvidas\" em vez de adivinhar."

cd "$WT"
claude -p "$PROMPT" \
  --model "$WORKER_MODEL" \
  --output-format json \
  --permission-mode acceptEdits \
  --allowedTools "Read" "Edit" "Write" "Glob" "Grep" "Bash(git diff:*)" "Bash(git status:*)" "Bash(npm test:*)" "Bash(npm run:*)" \
  > "$OUT" || echo "AVISO: worker saiu com erro; veja $OUT"

# O juiz é o teste, não a opinião do worker.
TEST_STATUS="não executado (defina TEST_CMD)"
if [[ -n "$TEST_CMD" ]]; then
  if bash -c "$TEST_CMD"; then TEST_STATUS="PASSOU"; else TEST_STATUS="FALHOU"; fi
fi

echo
echo "=== Resumo para o orquestrador ==="
echo "Branch:    $BRANCH"
echo "Worktree:  $WT"
echo "Resultado: $OUT"
echo "Testes:    $TEST_STATUS"
git diff --stat HEAD
echo "Para aceitar:  git merge $BRANCH   |  Para descartar:  git worktree remove --force '$WT' && git branch -D $BRANCH"
