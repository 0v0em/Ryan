#!/usr/bin/env python3
"""Local stdio MCP harness for testing and reusing user-authored tools."""

import argparse
import ast
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


NAME = re.compile(r"[a-z][a-z0-9_]{0,47}")
PROTOCOLS = {"2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"}
RUNNER = """
import json
import runpy
import sys

main = runpy.run_path(sys.argv[1])["main"]
print(json.dumps(main(json.load(sys.stdin)), allow_nan=False))
"""


class ToolError(Exception):
    """An error returned to the MCP client as an unsuccessful tool call."""


def json_value(value):
    return json.dumps(value, allow_nan=False, sort_keys=True)


class ToolRegistry:
    def __init__(self, root):
        self.root = Path(root).resolve()
        self.root.mkdir(parents=True, exist_ok=True)

    def path(self, name):
        if not isinstance(name, str) or not NAME.fullmatch(name):
            raise ToolError("Use a lowercase tool name with letters, numbers, or underscores.")
        return self.root / (name + ".json")

    def entries(self):
        for path in sorted(self.root.glob("*.json")):
            if NAME.fullmatch(path.stem) and path.is_file() and not path.is_symlink():
                yield self.read(path.stem)

    def read(self, name):
        path = self.path(name)
        if path.is_symlink() or not path.is_file():
            raise ToolError("No published tool named " + name + ".")
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as error:
            raise ToolError("Could not read the published tool.") from error

    def publish(self, name, description, source, tests):
        path = self.path(name)
        if path.exists() or path.is_symlink():
            raise ToolError("This name is already published. Choose a new version name.")
        if not isinstance(description, str) or not description.strip() or len(description) > 240:
            raise ToolError("Provide a description of at most 240 characters.")
        if not isinstance(source, str) or not source.strip() or len(source) > 24000:
            raise ToolError("Provide Python source of at most 24000 characters.")
        try:
            tree = ast.parse(source)
        except SyntaxError as error:
            raise ToolError(f"Python syntax error at line {error.lineno}: {error.msg}") from error
        if not any(isinstance(node, ast.FunctionDef) and node.name == "main" for node in tree.body):
            raise ToolError("The tool must define main(arguments) at module level.")
        if not isinstance(tests, list) or not 1 <= len(tests) <= 8:
            raise ToolError("Provide between one and eight tests.")
        for case in tests:
            if not isinstance(case, dict) or not isinstance(case.get("arguments"), dict) or "expected" not in case:
                raise ToolError("Each test needs an arguments object and an expected JSON value.")
        for index, case in enumerate(tests, start=1):
            result = self.execute(source, case["arguments"])
            if json_value(result) != json_value(case["expected"]):
                raise ToolError(f"Test {index} failed. No tool was published.")
        record = {"name": name, "description": description.strip(), "source": source, "tests": tests}
        with tempfile.TemporaryDirectory(dir=self.root) as staging:
            candidate = Path(staging) / "tool.json"
            candidate.write_text(json_value(record), encoding="utf-8")
            try:
                os.link(candidate, path)
            except FileExistsError as error:
                raise ToolError("A tool with this name was published concurrently.") from error
        return {"name": name, "passed": len(tests)}

    def run(self, name, arguments):
        return self.execute(self.read(name)["source"], arguments)

    def execute(self, source, arguments):
        if not isinstance(arguments, dict):
            raise ToolError("Tool arguments must be a JSON object.")
        payload = json_value(arguments).encode("utf-8")
        if len(payload) > 65536:
            raise ToolError("Tool arguments exceed 64 KiB.")
        with tempfile.TemporaryDirectory(dir=self.root) as scratch:
            script = Path(scratch) / "tool.py"
            script.write_text(source, encoding="utf-8")
            env = {"PATH": os.defpath}
            for name in ("SYSTEMROOT", "WINDIR", "TEMP", "TMP"):
                if name in os.environ:
                    env[name] = os.environ[name]
            with tempfile.TemporaryFile() as stdout, tempfile.TemporaryFile() as stderr:
                try:
                    result = subprocess.run(
                        [sys.executable, "-I", "-X", "utf8", "-c", RUNNER, str(script)],
                        input=payload,
                        stdout=stdout,
                        stderr=stderr,
                        cwd=self.root,
                        env=env,
                        check=False,
                        timeout=3,
                    )
                except subprocess.TimeoutExpired as error:
                    raise ToolError("The tool exceeded its three-second execution limit.") from error
                if result.returncode:
                    stderr.seek(0, os.SEEK_END)
                    stderr.seek(max(0, stderr.tell() - 512))
                    error = stderr.read().decode("utf-8", errors="replace").strip().splitlines()
                    raise ToolError(error[-1] if error else "The Python tool failed.")
                stdout.seek(0)
                output = stdout.read(65537)
        if len(output) > 65536:
            raise ToolError("Tool output exceeds 64 KiB.")
        try:
            return json.loads(output)
        except ValueError as error:
            raise ToolError("The tool must return a single JSON value.") from error


NAME_SCHEMA = {"type": "string", "pattern": NAME.pattern}
ARGUMENTS_SCHEMA = {"type": "object"}
LIST = "ryan_list_created_tools"
RUN = "ryan_run_created_tool"
CREATE = "ryan_create_tool"


def tool(name, description, properties, required):
    return {
        "name": name,
        "description": description,
        "inputSchema": {
            "type": "object",
            "properties": properties,
            "required": required,
            "additionalProperties": False,
        },
    }


def tool_specs(authoring):
    tools = [
        tool(LIST, "List Python tools already verified and published in this workspace.", {}, []),
        tool(RUN, "Run a published workspace tool by name and return its JSON result.",
             {"name": NAME_SCHEMA, "arguments": ARGUMENTS_SCHEMA}, ["name", "arguments"]),
    ]
    if authoring:
        tools.append(tool(
            CREATE,
            "Write a Python tool with main(arguments), execute its tests, and publish it after all tests pass.",
            {
                "name": NAME_SCHEMA,
                "description": {"type": "string"},
                "source": {"type": "string"},
                "tests": {"type": "array", "minItems": 1, "maxItems": 8, "items": {
                    "type": "object",
                    "properties": {"arguments": ARGUMENTS_SCHEMA, "expected": {}},
                    "required": ["arguments", "expected"],
                }},
            },
            ["name", "description", "source", "tests"],
        ))
    return tools


def tool_result(registry, authoring, params):
    name = params.get("name")
    args = params.get("arguments", {})
    try:
        if not isinstance(args, dict):
            raise ToolError("Expected a tool argument object.")
        if name == LIST:
            value = [
                {key: entry[key] for key in ("name", "description")}
                for entry in registry.entries()
            ]
        elif name == RUN:
            value = registry.run(args.get("name"), args.get("arguments"))
        elif name == CREATE and authoring:
            value = registry.publish(
                args.get("name"), args.get("description"), args.get("source"), args.get("tests")
            )
        else:
            raise ToolError("Unknown or unavailable tool.")
        return {"content": [{"type": "text", "text": json_value(value)}]}
    except (ToolError, OSError, ValueError) as error:
        return {"isError": True, "content": [{"type": "text", "text": str(error)}]}


def dispatch(registry, authoring, message):
    if not isinstance(message, dict) or message.get("jsonrpc") != "2.0":
        return error_response(None, -32600, "Invalid request")
    if "id" not in message:
        return None
    rid = message["id"]
    method = message.get("method")
    params = message.get("params", {})
    if not isinstance(params, dict):
        return error_response(rid, -32602, "Invalid params")
    if method == "initialize":
        requested = params.get("protocolVersion")
        result = {
            "protocolVersion": requested if isinstance(requested, str) and requested in PROTOCOLS else "2025-06-18",
            "capabilities": {"tools": {"listChanged": False}},
            "serverInfo": {"name": "Ryan Workspace Tool Harness", "version": "1.0.0"},
        }
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": tool_specs(authoring)}
    elif method == "tools/call":
        result = tool_result(registry, authoring, params)
    else:
        return error_response(rid, -32601, "Method not found")
    return {"jsonrpc": "2.0", "id": rid, "result": result}


def error_response(rid, code, message):
    return {"jsonrpc": "2.0", "id": rid, "error": {"code": code, "message": message}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, help="Private workspace tool registry directory.")
    parser.add_argument("--allow-authoring", action="store_true", help="Allow model-authored code to run tests and publish.")
    args = parser.parse_args()
    registry = ToolRegistry(args.root)
    sys.stdin.reconfigure(encoding="utf-8")
    sys.stdout.reconfigure(encoding="utf-8")
    for line in sys.stdin:
        try:
            response = dispatch(registry, args.allow_authoring, json.loads(line))
        except json.JSONDecodeError:
            response = error_response(None, -32700, "Parse error")
        if response is not None:
            print(json.dumps(response, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
