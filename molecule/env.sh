# Source this before running molecule or the linters:  . molecule/env.sh
# Uses the project-local virtualenv and collections, and Docker Desktop's socket when present.
_role_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
export PATH="${_role_dir}/.venv/bin:${PATH}"
export ANSIBLE_COLLECTIONS_PATH="${_role_dir}/.venv/collections"
export ANSIBLE_ROLES_PATH="$(dirname "${_role_dir}")"
if [ -z "${DOCKER_HOST:-}" ] && [ ! -S /var/run/docker.sock ] && [ -S "${HOME}/.docker/run/docker.sock" ]; then
  export DOCKER_HOST="unix://${HOME}/.docker/run/docker.sock"
fi
unset _role_dir
