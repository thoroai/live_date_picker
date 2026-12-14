import { describe, test, expect } from "vitest";

import { previewCells } from "./calendar_hook";

describe("previewCells", () => {
  test("an end hovered after the start previews the cells between them", () => {
    expect(
      previewCells({
        targetIndex: 9,
        anchorIndex: 3,
        editing: "end",
        selectedCount: 1,
      })
    ).toEqual({ first: 3, last: 9, keepSelection: false });
  });

  test("a start hovered before the end previews the cells between them", () => {
    expect(
      previewCells({
        targetIndex: 2,
        anchorIndex: 8,
        editing: "start",
        selectedCount: 1,
      })
    ).toEqual({ first: 2, last: 8, keepSelection: false });
  });

  test("a start hovered after a lone end keeps that day shown", () => {
    expect(
      previewCells({
        targetIndex: 12,
        anchorIndex: 4,
        editing: "start",
        selectedCount: 1,
      })
    ).toEqual({ first: 12, last: 12, keepSelection: true });
  });

  test("a start hovered after the end of a range clears the range", () => {
    expect(
      previewCells({
        targetIndex: 12,
        anchorIndex: 4,
        editing: "start",
        selectedCount: 5,
      })
    ).toEqual({ first: 12, last: 12, keepSelection: false });
  });

  test("an anchor in an earlier month runs the preview off the grid's start", () => {
    expect(
      previewCells({
        targetIndex: 5,
        anchorIndex: -1,
        editing: "end",
        selectedCount: 0,
      })
    ).toEqual({ first: -1, last: 5, keepSelection: false });
  });
});
