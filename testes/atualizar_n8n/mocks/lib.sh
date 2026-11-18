# Funcoes comuns das ferramentas falsas. MOCK_* e T_* chegam como caminhos do
# Windows e sao usados com barras normais, sem precisar do cygpath.
export PATH="/usr/bin:$PATH"
S="${MOCK_STATE//\\//}"
PF="${T_PF//\\//}"
SHIM="${MOCK_SHIM//\\//}"

log() { echo "$*" >> "$S/calls.log"; }

# Simula o que a instalacao do Docker Desktop deixa no disco.
install_fake_docker() {
  local d="$PF/Docker/Docker"
  mkdir -p "$d/resources/bin"
  : > "$d/Docker Desktop.exe"
  cp "$SHIM" "$d/DockerCli.exe"
  cp "$SHIM" "$d/resources/bin/docker.exe"
}
