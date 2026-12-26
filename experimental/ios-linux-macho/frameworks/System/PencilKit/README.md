# PencilKit

## What is there

- `PKDrawing` with strokes, points and masks, joined, moved and scaled; `image(from:scale:)`; `PKInk` in the seven kinds; the tools.
- `PKCanvasView`: a finger draws (or scrolls, by `drawingPolicy`), two fingers scroll and zoom, the bitmap and the vector eraser, undo and redo through the responder
  chain's undo manager, the delegate's messages. Ink is kept in tiles of the screen's surroundings.
- `PKToolPicker` with its observers: a palette with the tools, colours, undo and redo, which follows the first responder.
- **`dataRepresentation()` is a form of our own**, a property list after the line `apksim drawing 1`, because Apple's is not documented. It reads back what it wrote. A
  drawing that a device saved is refused with an error and the gap `PencilKit: a drawing in Apple's form is not read`; a device cannot read ours either.

## What is missing, each with a gap when it is used

The lasso selects nothing, the ruler is not drawn, and the tool picker does not keep its state between launches. Without a gap: the palette has no
control for a width, and does not show `accessoryItem` or custom items' own attributes. Not written: what iOS 26 and later added (`PKStrokeRecognizer`,
identities of strokes, erasing along a path). There is no pencil: pressure and tilt are constant, hover and double tap never come.

## UNDOCUMENTED, so guessed

The identifiers of inks and items; the widths, their limits and how each ink looks; that the curve begins and ends at the first and last
control point; that an empty drawing's bounds are `CGRectNull`; that `canvasViewDrawingDidChange` comes when the app sets a drawing too; that the eraser's
width is on the screen, whatever the zoom; how colours change in dark mode; the palette's look.

## How it was checked

`apps/CheckPencilKit` draws, erases, undoes and scrolls by touches, zooms by the canvas's `zoomScale` (not by a pinch), and looks at the
pixels; it writes and reads drawings, damaged ones too.
