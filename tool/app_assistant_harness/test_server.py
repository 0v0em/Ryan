import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from server import CREATE, LIST, RUN, ToolRegistry, dispatch


SOURCE = 'def main(args):\n    return {"count": len(args["text"])}\n'
SAMPLE = {"arguments": {"text": "Ryan"}, "expected": {"count": 4}}


class ToolHarnessTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.registry = ToolRegistry(self.temp.name)

    def call(self, tool, arguments, authoring=True):
        return dispatch(self.registry, authoring, {
            "jsonrpc": "2.0",
            "id": 1,
            "method": "tools/call",
            "params": {"name": tool, "arguments": arguments},
        })["result"]

    def test_creates_and_runs_verified_tool(self):
        response = self.call(CREATE, {
            "name": "count_chars", "description": "Count characters.",
            "source": SOURCE, "tests": [SAMPLE],
        })
        self.assertEqual(json.loads(response["content"][0]["text"]), {"name": "count_chars", "passed": 1})
        listing = self.call(LIST, {}, authoring=False)
        self.assertEqual(len(json.loads(listing["content"][0]["text"])), 1)
        result = self.call(RUN, {"name": "count_chars", "arguments": {"text": "你好"}}, authoring=False)
        self.assertEqual(json.loads(result["content"][0]["text"]), {"count": 2})

    def test_rejects_failed_test_and_authoring_without_grant(self):
        params = {"name": "count_chars", "description": "Test", "source": SOURCE, "tests": [SAMPLE]}
        self.assertTrue(self.call(CREATE, params, authoring=False)["isError"])
        params["tests"] = [{**SAMPLE, "expected": {"count": 100}}]
        self.assertTrue(self.call(CREATE, params)["isError"])
        params.update(name="../count_chars", tests=[SAMPLE])
        self.assertTrue(self.call(CREATE, params)["isError"])
        self.assertEqual(list(self.registry.entries()), [])

    def test_stdio_initializes_and_lists_tools(self):
        frames = [
            {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}},
            {"jsonrpc": "2.0", "method": "notifications/initialized"},
            {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
        ]
        result = subprocess.run(
            [sys.executable, str(Path(__file__).with_name("server.py")), "--root", self.temp.name],
            input="\n".join(json.dumps(frame) for frame in frames) + "\n",
            text=True, capture_output=True, check=True, timeout=10,
        )
        greeting, listing = map(json.loads, result.stdout.splitlines())
        self.assertEqual(greeting["result"]["protocolVersion"], "2025-06-18")
        self.assertEqual([tool["name"] for tool in listing["result"]["tools"]], [LIST, RUN])


if __name__ == "__main__":
    unittest.main()
