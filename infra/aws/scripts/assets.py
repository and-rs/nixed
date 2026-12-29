"""Manage private font assets in S3 and Nix netrc authentication via gh."""

import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlparse

AWS_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = AWS_ROOT.parents[1]
MANIFEST_PATH = REPO_ROOT / "modules" / "packages" / "_private_fonts_manifest.nix"
DEFAULT_NETRC_PATH = Path("/etc/nix/nixed-netrc")
GITHUB_USER = "and-rs"
NAME_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,127}$")


def run(*args, capture=True, **kwargs):
    return subprocess.run(
        args,
        check=True,
        text=True,
        stdout=subprocess.PIPE if capture else None,
        **kwargs,
    ).stdout


def tf_outputs():
    return {
        key: item["value"]
        for key, item in json.loads(
            run("terraform", "-chdir=infra", "output", "-json", cwd=AWS_ROOT)
        ).items()
    }


def validate_name(value: str) -> str:
    if not NAME_RE.fullmatch(value):
        raise argparse.ArgumentTypeError(f"invalid font name: {value}")
    return value


def nix_sri_hash(path: Path) -> str:
    return run(
        "nix",
        "--extra-experimental-features",
        "nix-command flakes",
        "hash",
        "file",
        "--sri",
        str(path),
    ).strip()


def manifest_base_url() -> str:
    return run(
        "nix",
        "--extra-experimental-features",
        "nix-command flakes",
        "eval",
        "--raw",
        "--impure",
        "--expr",
        f"(import {MANIFEST_PATH}).baseUrl",
    ).strip()


def write_netrc(url: str | None, output: Path, user: str) -> None:
    target_url = (url or "").strip()
    if not target_url:
        if not MANIFEST_PATH.is_file():
            raise ValueError(
                f"manifest not found at {MANIFEST_PATH}; pass --url explicitly"
            )
        target_url = manifest_base_url()
    if not target_url:
        raise ValueError(f"baseUrl is empty in {MANIFEST_PATH}; pass --url explicitly")

    host = urlparse(target_url).hostname
    if not host:
        raise ValueError(f"could not parse hostname from URL: {target_url}")

    token = run(
        "gh", "auth", "token", "--hostname", "github.com", "--user", user
    ).strip()
    if not token or "\n" in token or "\r" in token:
        raise ValueError(f"failed to retrieve a valid GitHub token for user {user}")

    owner = run("id", "-un").strip()
    content = f"machine {host}\n  login {user}\n  password {token}\n"
    with tempfile.TemporaryDirectory() as directory:
        staged = Path(directory) / "nixed-netrc"
        staged.touch(mode=0o600)
        staged.write_text(content, encoding="utf-8")
        run("sudo", "install", "-d", "-m", "755", str(output.parent), capture=False)
        run(
            "sudo",
            "install",
            "-o",
            owner,
            "-m",
            "600",
            str(staged),
            str(output),
            capture=False,
        )
    print(f"Installed netrc for {host} at {output} (owner: {owner})")


def upload_font(src: Path, name: str) -> None:
    if not src.exists():
        raise ValueError(f"source path does not exist: {src}")
    config = tf_outputs()
    bucket = config["assets_bucket"]
    archive = f"{name}.tar.gz"

    with tempfile.TemporaryDirectory() as directory:
        tarball = Path(directory) / archive
        run(
            "tar",
            "--sort=name",
            "--mtime=UTC 1970-01-01",
            "--owner=0",
            "--group=0",
            "--numeric-owner",
            "-C",
            str(src.parent),
            "-czf",
            str(tarball),
            src.name,
        )
        sri = nix_sri_hash(tarball)
        run(
            "aws",
            "s3",
            "cp",
            str(tarball),
            f"s3://{bucket}/fonts/{archive}",
            capture=False,
        )
        print(
            json.dumps(
                {"name": name, "hash": sri, "bucket": bucket},
                indent=2,
            )
        )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    netrc_cmd = sub.add_parser(
        "netrc", help="Write /etc/nix/nixed-netrc using gh auth token."
    )
    netrc_cmd.add_argument("--url", default=None, help="Assets Lambda URL override.")
    netrc_cmd.add_argument("--output", type=Path, default=DEFAULT_NETRC_PATH)
    netrc_cmd.add_argument("--user", default=GITHUB_USER)

    upload_cmd = sub.add_parser(
        "font-upload", help="Tar and upload a font directory to S3."
    )
    upload_cmd.add_argument("src", type=Path)
    upload_cmd.add_argument("name", type=validate_name)

    args = parser.parse_args()
    if args.command == "netrc":
        write_netrc(args.url, args.output, args.user)
    else:
        upload_font(args.src, args.name)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        print(
            f"{Path(error.cmd[0]).name} failed (exit {error.returncode})",
            file=sys.stderr,
        )
        sys.exit(error.returncode)
    except (ValueError, KeyError, OSError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
