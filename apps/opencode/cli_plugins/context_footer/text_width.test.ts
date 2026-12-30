import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { compactPath } from "./text_width";

describe("compact path", () => {
  it("preserves graphemes when clipping a path", () => {
    const path = "/tmp/project/a👩‍💻bcdef";
    const compacted = compactPath(path, 9);

    assert.equal(compacted, "/…/a👩‍💻…ef");
  });
});
