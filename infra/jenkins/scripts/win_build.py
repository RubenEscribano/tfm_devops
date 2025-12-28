import base64
import os
import subprocess
import sys
import time


def require_env(name: str) -> str:
    val = os.environ.get(name, "").strip()
    if not val:
        raise SystemExit(f"Missing env var {name}")
    return val


def main() -> None:
    ip = require_env("WIN_IP")
    pw = require_env("WIN_PW")
    repo = require_env("REPO_URL")
    ref = os.environ.get("REPO_REF", "master").strip()
    ps1_b64 = require_env("PS1_B64")
    spec_b64 = require_env("SPEC_B64")

    with open("/tmp/ssh_key", "r", encoding="ascii") as fh:
        priv_key = fh.read()

    ssh_repo = repo
    if repo.lower().startswith("https://bitbucket.org/pisof/macrospython"):
        ssh_repo = "git@bitbucket.org:Pisof/macrospython.git"

    try:
        import winrm  # type: ignore  # noqa: F401
    except Exception:
        subprocess.check_call([sys.executable, "-m", "pip", "install", "--quiet", "pywinrm"])
        import winrm  # type: ignore  # noqa: F401

    session = winrm.Session(
        f"https://{ip}:5986/wsman",
        auth=("Administrator", pw),
        transport="ntlm",
        server_cert_validation="ignore",
        read_timeout_sec=60,
        operation_timeout_sec=30,
    )

    deadline = time.time() + 600
    last_err = None
    while time.time() < deadline:
        try:
            r = session.run_cmd("cmd.exe", ["/c", "echo winrm-ready"])
            if r.status_code == 0:
                break
        except Exception as exc:  # pragma: no cover - best effort loop
            last_err = exc
            time.sleep(10)
    else:
        raise SystemExit(f"WinRM no respondió en 10 minutos: {last_err}")

    def write_bytes_remote(path: str, data_b64: str, label: str) -> None:
        r = session.run_cmd(
            "powershell",
            [
                "-NoLogo",
                "-NoProfile",
                "-NonInteractive",
                "-Command",
                f"[IO.File]::WriteAllBytes('{path}',[Convert]::FromBase64String('{data_b64}'))",
            ],
        )
        if r.status_code != 0:
            raise SystemExit(f"Failed to write {label}: {r.std_err.decode(errors='ignore')}")

    write_bytes_remote("C:\\win_build.ps1", ps1_b64, "PS1")
    write_bytes_remote("C:\\MacrosPython.spec", spec_b64, "spec")

    key_b64 = base64.b64encode(priv_key.encode("ascii")).decode()
    r = session.run_cmd(
        "powershell",
        [
            "-NoLogo",
            "-NoProfile",
            "-NonInteractive",
            "-File",
            "C:\\win_build.ps1",
            "-Repo",
            ssh_repo,
            "-Ref",
            ref,
            "-KeyB64",
            key_b64,
            "-SpecPath",
            "C:\\MacrosPython.spec",
        ],
    )

    stdout = r.std_out.decode(errors="ignore")
    stderr = r.std_err.decode(errors="ignore")
    if stderr:
        print(stderr, file=sys.stderr)

    artifact_b64 = None
    artifact_name = "windows-dist.exe"
    for line in stdout.splitlines():
        if line.startswith("ARTIFACT_NAME="):
            val = line.split("=", 1)[1].strip()
            if val:
                artifact_name = val
            continue
        if line.startswith("ARTIFACT_B64="):
            artifact_b64 = line.split("=", 1)[1].strip()
            continue
        print(line)

    if r.status_code != 0:
        raise SystemExit(f"PowerShell script failed ({r.status_code})")
    if not artifact_b64:
        raise SystemExit("No se encontró ARTIFACT_B64 en la salida de win_build.ps1")

    out_dir = "/workspace/infra/artifacts"
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, artifact_name)
    with open(out_path, "wb") as fh:
        fh.write(base64.b64decode(artifact_b64))
    print(f"Artefactos guardados en {out_path}")


if __name__ == "__main__":
    main()
