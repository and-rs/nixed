import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { runningAgents } from "./agent_count";

type Status = "idle" | "running";

describe("running agents count", () => {
  it("counts running descendants in the current session's root family, excluding the root and other sessions", () => {
    const running = new Set(["root", "child", "grandchild", "other-child"]);
    const roots = new Map([
      ["child", "root"],
      ["idle-child", "root"],
      ["grandchild", "root"],
      ["other-child", "other-root"],
      ["idle-only", "idle-root"],
    ]);
    const families = new Map([
      ["root", ["root", "child", "idle-child", "grandchild"]],
      ["other-root", ["other-root", "other-child"]],
      ["idle-root", ["idle-root", "idle-only"]],
    ]);
    const sessions = {
      root: (id: string) => roots.get(id) ?? id,
      family: (id: string) => families.get(id) ?? [],
      status(id: string): Status {
        if (running.has(id)) return "running";
        return "idle";
      },
    };

    assert.equal(runningAgents(sessions, "root"), 2);
    assert.equal(runningAgents(sessions, "child"), 2);
    assert.equal(runningAgents(sessions, "grandchild"), 2);
    assert.equal(runningAgents(sessions, "other-root"), 1);
    assert.equal(runningAgents(sessions, "other-child"), 1);
    assert.equal(runningAgents(sessions, "idle-root"), 0);
    assert.equal(runningAgents(sessions, undefined), 0);
  });
});
