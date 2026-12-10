#!/usr/bin/env sh
set -eu

MODE="${1:-deploy}"

SSH_HOST="${SSH_HOST:?falta la variable SSH_HOST (usuario@host)}"
SSH_PORT="${SSH_PORT:-22}"
PROJECT_NAME="${CI_PROJECT_PATH_SLUG:?falta CI_PROJECT_PATH_SLUG}"

KH_FILE="$(mktemp)"
KEY_FILE=""
TAR_FILE=""

cleanup() {
  rm -f "$KH_FILE"
  [ -n "$KEY_FILE" ] && rm -f "$KEY_FILE" || true
  [ -n "$TAR_FILE" ] && rm -f "$TAR_FILE" || true
}
trap cleanup EXIT

SSH_OPTS="-p $SSH_PORT -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$KH_FILE -o ConnectTimeout=15"

if [ -n "${SSH_PRIVATE_KEY:-}" ]; then
  KEY_FILE="$(mktemp)"
  printf '%s\n' "$SSH_PRIVATE_KEY" > "$KEY_FILE"
  chmod 600 "$KEY_FILE"
  SSH_OPTS="$SSH_OPTS -i $KEY_FILE"
  remote() { ssh $SSH_OPTS "$SSH_HOST" "$@"; }
elif [ -n "${SSH_PASSWORD:-}" ]; then
  command -v sshpass >/dev/null 2>&1 || {
    echo "ERROR: SSH_PASSWORD definida pero falta 'sshpass' en el runner." >&2
    exit 1
  }
  export SSHPASS="$SSH_PASSWORD"
  remote() { sshpass -e ssh $SSH_OPTS "$SSH_HOST" "$@"; }
else
  echo "ERROR: definí SSH_PRIVATE_KEY o SSH_PASSWORD en las variables de CI/CD." >&2
  exit 1
fi

if [ "$MODE" = "--check" ]; then
  echo "Cliente SSH local: $(command -v ssh || echo 'NO ENCONTRADO')"
  echo "sshpass local: $(command -v sshpass || echo 'no instalado')"
  echo "--- Verificando SSH a $SSH_HOST ---"
  remote 'echo "host: $(hostname)"; echo "user: $(whoami)"; echo "tar remoto: $(command -v tar || echo no)"; echo "sshpass remoto: $(command -v sshpass || echo no)"; docker info --format "docker: {{.ServerVersion}}"; docker compose version | head -n 1'
  exit 0
fi

DEPLOY_PATH="${DEPLOY_PATH:?falta la variable DEPLOY_PATH (ruta absoluta en el servidor)}"
: "${MSSQL_SA_PASSWORD:?falta MSSQL_SA_PASSWORD}"
: "${JWT_KEY:?falta JWT_KEY}"

for value in "$MSSQL_SA_PASSWORD" "$JWT_KEY" "${FRONTEND_URL:-}"; do
  case "$value" in
    *"'"*)
      echo "ERROR: las variables de entorno no deben contener comillas simples." >&2
      exit 1
      ;;
  esac
done

echo "Empaquetando proyecto..."
TAR_FILE="$(mktemp)"
git -c safe.directory='*' -C "$CI_PROJECT_DIR" archive --format=tar.gz -o "$TAR_FILE" HEAD

echo "Copiando a $SSH_HOST:$DEPLOY_PATH ..."
remote "mkdir -p '$DEPLOY_PATH'"
remote "tar xzf - -C '$DEPLOY_PATH'" < "$TAR_FILE"
rm -f "$TAR_FILE"
TAR_FILE=""

echo "Escribiendo variables de entorno en el servidor..."
{
  printf "MSSQL_SA_PASSWORD='%s'\n" "$MSSQL_SA_PASSWORD"
  printf "JWT_KEY='%s'\n" "$JWT_KEY"
  printf "FRONTEND_URL='%s'\n" "${FRONTEND_URL:-}"
  printf "ASPNETCORE_ENVIRONMENT='%s'\n" "${ASPNETCORE_ENVIRONMENT:-Production}"
} | remote "umask 077 && cat > '$DEPLOY_PATH/.env'"

echo "Levantando stack en el servidor..."
remote "cd '$DEPLOY_PATH' && docker compose -p '$PROJECT_NAME' up -d --build && docker compose -p '$PROJECT_NAME' ps"
