"""Pydantic AI coding workhorse — Michael's primary harness (ruled 2026-11-18).

A bounded, single-task coding agent: read/write files and run commands
inside one work directory, then report. Two lanes:

  --lane openrouter (default): any OpenRouter slug; key extracted at run
      time from Pi's credential store (never printed, never logged).
  --lane codex: Michael's ChatGPT subscription via the Codex provider;
      credentials load/save through ~/.pydantic-ai-harness/codex-credentials.json
      so refresh-token rotations persist. Re-login with login_codex.py.
  --lane gemini: Gemini API (AI Studio key) via the custom.google-ai-studio
      connection's surrogate credential, moved to the registered ?key=
      placement by an HTTP hook (the header placement is NOT swapped at
      egress and Google rejects it). --tier picks the service tier,
      DEFAULT flex (Michael's ruling, 2026-11-20: half price, best-effort;
      Antigravity is the fast lane). Flex requests that queue too long can
      be disconnected by intermediaries, so the run retries connection
      errors a few times.

Tools return error strings and never raise (a cheap model fumbling a tool
argument must not crash the run — trial lesson, 2026-11-18).

Usage:
  harness.py --dir <workdir> --task "..." [--model <slug-or-name>]
  harness.py --dir <workdir> --task-file brief.md [--lane codex]
"""
import argparse
import asyncio
import dataclasses
import functools
import json
import os
import subprocess
import sys


def _logged(fn):
    """Wrap a tool so every call lands in the run log immediately (flushed).

    Added 2026-12-09 (quick-win hardening): before this, the harness printed
    nothing until the run ended, so a dead run and a quiet run looked alike.
    """

    @functools.wraps(fn)
    def wrapper(*a, **kw):
        label = ", ".join(str(x)[:80] for x in a)
        print(f"[tool] {fn.__name__}({label})", flush=True)
        return fn(*a, **kw)

    return wrapper

WORKDIR = None  # set in main()


def _confine(path: str) -> str:
    p = os.path.normpath(os.path.join(WORKDIR, path))
    if not (p == WORKDIR or p.startswith(WORKDIR + os.sep)):
        raise ValueError(f"path escapes the work directory: {path}")
    return p


def read_file(path: str) -> str:
    """Read a text file inside the work directory."""
    try:
        with open(_confine(path), encoding="utf-8", errors="replace") as f:
            data = f.read()
        return data[:60000]
    except Exception as e:
        return f"ERROR: {type(e).__name__}: {e}"


def write_file(path: str, content: str) -> str:
    """Write a text file inside the work directory (creates parent dirs)."""
    try:
        p = _confine(path)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w", encoding="utf-8") as f:
            f.write(content)
        return f"WROTE {path} ({len(content)} chars)"
    except Exception as e:
        return f"ERROR: {type(e).__name__}: {e}"


def list_files(subdir: str = ".") -> str:
    """List files inside the work directory (skips .git and node_modules)."""
    try:
        base = _confine(subdir)
        out = []
        for root, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in (".git", "node_modules", "__pycache__")]
            for name in files:
                out.append(os.path.relpath(os.path.join(root, name), WORKDIR))
            if len(out) > 400:
                break
        return "\n".join(sorted(out)[:400]) or "(empty)"
    except Exception as e:
        return f"ERROR: {type(e).__name__}: {e}"


def run_command(command: str) -> str:
    """Run a shell command in the work directory (120 s cap). Returns exit code + output tail."""
    try:
        r = subprocess.run(
            command, shell=True, cwd=WORKDIR, capture_output=True, text=True, timeout=120
        )
        out = (r.stdout or "") + (r.stderr or "")
        return f"exit={r.returncode}\n{out[-6000:]}"
    except subprocess.TimeoutExpired:
        return "ERROR: command timed out at 120 s"
    except Exception as e:
        return f"ERROR: {type(e).__name__}: {e}"


SYSTEM = (
    "You are a bounded coding agent working in one directory. Use the tools to "
    "complete exactly the task given — nothing beyond it. Read files before "
    "editing them. After changing code, run the project's tests (or the test "
    "command named in the task) and fix failures you introduced. When the task "
    "is complete and verified, reply with a short summary starting with "
    "TASK_DONE."
)


def build_openrouter_model(slug: str):
    from pydantic_ai.models.openrouter import OpenRouterModel
    from pydantic_ai.providers.openrouter import OpenRouterProvider

    # GitHub Actions runners (2026-12-09 FP4 migration) pass the key via env;
    # local runs keep extracting it from Pi's credential store at run time.
    key = os.environ.get("OPENROUTER_API_KEY")
    if not key:
        auth = json.load(open(os.path.expanduser("~/.pi/agent/auth.json")))
        key = auth["openrouter"]["key"]
    return OpenRouterModel(slug, provider=OpenRouterProvider(api_key=key))


def build_codex_model(name: str):
    from pydantic_ai.models.openai_codex import OpenAICodexModel
    from pydantic_ai.providers.openai_codex import (
        OpenAICodexCredentials,
        OpenAICodexProvider,
    )

    cred_file = os.path.expanduser("~/.pydantic-ai-harness/codex-credentials.json")

    class FileSource:
        async def load(self):
            return OpenAICodexCredentials(**json.load(open(cred_file)))

        async def save(self, credentials):
            tmp = cred_file + ".tmp"
            with open(tmp, "w") as f:
                json.dump(dataclasses.asdict(credentials), f)
            os.chmod(tmp, 0o600)
            os.replace(tmp, cred_file)

    return OpenAICodexModel(name, provider=OpenAICodexProvider(credential_source=FileSource()))


def build_gemini_model(name: str):
    """Gemini API model authenticated by the AI Studio connection's surrogate.

    The connection's registered placement is the ?key= query parameter —
    that is the only placement the egress credential swap honors (the
    x-goog-api-key header reaches Google unswapped and is rejected). The
    hook below moves the key onto the URL and strips the header.
    """
    sys.path.insert(0, "/opt/muse/skills/custom-connector-setup/bin")
    from dynamic_credentials import dynamic_credential_entry

    import httpx2
    from pydantic_ai.models.google import GoogleModel
    from pydantic_ai.providers.google import GoogleProvider

    entry = dynamic_credential_entry("custom.google-ai-studio")
    key = str(entry["surrogate"]).strip()

    async def _place_key(request):
        request.url = request.url.copy_add_param("key", key)
        if "x-goog-api-key" in request.headers:
            del request.headers["x-goog-api-key"]

    http_client = httpx2.AsyncClient(event_hooks={"request": [_place_key]}, timeout=900.0)
    return GoogleModel(name, provider=GoogleProvider(api_key=key, http_client=http_client))


async def amain():
    global WORKDIR
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--task", default=None)
    ap.add_argument("--task-file", default=None)
    ap.add_argument("--lane", choices=["openrouter", "codex", "gemini"], default="openrouter")
    ap.add_argument("--model", default=None)
    ap.add_argument("--tier", choices=["flex", "standard", "priority"], default="flex",
                    help="Gemini lane only: service tier (default flex per Michael's 2026-11-20 ruling)")
    ap.add_argument("--max-requests", type=int, default=60)
    ap.add_argument("--pack", default=None,
                    help="Context pack file prepended to the task (or <workdir>/CONTEXT_PACK.md if present)")
    args = ap.parse_args()

    WORKDIR = os.path.abspath(args.dir)
    if not os.path.isdir(WORKDIR):
        print(f"ERROR: not a directory: {WORKDIR}")
        return 2
    task = args.task
    if args.task_file:
        with open(args.task_file) as f:
            task = f.read()
    if not task:
        print("ERROR: --task or --task-file is required")
        return 2

    # Context pack (2026-12-09 hardening): pre-loaded project context so the
    # model does not burn its request budget re-reading files the supervisor
    # already knows it needs.
    pack = None
    if args.pack:
        with open(args.pack) as f:
            pack = f.read()
    else:
        auto_pack = os.path.join(WORKDIR, "CONTEXT_PACK.md")
        if os.path.isfile(auto_pack):
            with open(auto_pack) as f:
                pack = f.read()
    if pack:
        pack = pack[:120000]
        task = (
            "CONTEXT PACK — pre-loaded project context. Trust these contents; "
            "do not re-read files whose full text appears here.\n\n"
            + pack
            + "\n\n=== TASK ===\n\n"
            + task
        )
        print(f"NOTE: context pack loaded ({len(pack)} chars)", flush=True)

    from pydantic_ai import Agent
    from pydantic_ai.exceptions import (
        ModelConnectionError,
        ModelHTTPError,
        ModelRateLimitError,
        UsageLimitExceeded,
    )
    from pydantic_ai.settings import ModelSettings
    from pydantic_ai.usage import UsageLimits

    model_settings = None
    if args.lane == "codex":
        model = build_codex_model(args.model or "gpt-5.6-luna")
    elif args.lane == "gemini":
        model = build_gemini_model(args.model or "gemini-4-neon")
        if args.tier != "standard":
            model_settings = ModelSettings(service_tier=args.tier)
    else:
        model = build_openrouter_model(args.model or "thinkingmachines/inkling-2-small")

    agent = Agent(
        model,
        system_prompt=SYSTEM,
        tools=[_logged(read_file), _logged(write_file), _logged(list_files), _logged(run_command)],
    )
    limits = UsageLimits(request_limit=args.max_requests)
    print(
        f"START lane={args.lane} model={args.model} dir={WORKDIR} max_requests={args.max_requests}",
        flush=True,
    )
    # Transient-failure retry (2026-12-09 hardening, all lanes): a single
    # 429/5xx or dropped connection used to kill an OpenRouter run outright.
    # The task is bounded and the working tree persists across attempts, so
    # re-running after backoff is the recovery. UsageLimitExceeded is NOT
    # retried in-process: it exits 3 with a marker so the supervisor can
    # relaunch with a higher cap instead of looping on a spent budget.
    TRANSIENT_HTTP = {429, 500, 502, 503, 504}
    attempts = 5
    result = None
    for attempt in range(attempts):
        try:
            result = await agent.run(task, usage_limits=limits, model_settings=model_settings)
            break
        except UsageLimitExceeded as e:
            print(f"REQUEST_LIMIT_REACHED: {e}", flush=True)
            print(
                "NOTE: partial work may exist in the working tree; relaunch with a higher --max-requests to continue.",
                flush=True,
            )
            return 3
        except (ModelConnectionError, ModelRateLimitError) as e:
            if attempt + 1 >= attempts:
                raise
            backoff = 15 * (2**attempt)
            print(
                f"NOTE: transient failure ({type(e).__name__}) attempt {attempt + 1}/{attempts}; retrying in {backoff}s",
                flush=True,
            )
            await asyncio.sleep(backoff)
        except ModelHTTPError as e:
            if e.status_code not in TRANSIENT_HTTP or attempt + 1 >= attempts:
                raise
            backoff = 15 * (2**attempt)
            print(
                f"NOTE: transient HTTP {e.status_code} attempt {attempt + 1}/{attempts}; retrying in {backoff}s",
                flush=True,
            )
            await asyncio.sleep(backoff)
    print(result.output)
    print("USAGE:", result.usage)
    tiers = []
    for msg in result.all_messages():
        details = getattr(msg, "provider_details", None)
        if details and details.get("service_tier"):
            tiers.append(details["service_tier"])
    if tiers:
        print("SERVED_TIERS:", sorted(set(tiers)))
    return 0 if "TASK_DONE" in result.output else 1


if __name__ == "__main__":
    sys.exit(asyncio.run(amain()))
