"""Ledger: printing by formatters, a page renderer, items and the share sheet. What comes out is read from the PDF files."""
import re
import zlib

GAPS = {
    "UIKit printing: there is no printer, what is printed becomes a PDF in the app's container",
    "UIActivityViewController: a sheet with the items, Copy and the app's own activities, nothing else to share to",
}


def read(path):
    """The sizes of a PDF's pages, and what its streams hold."""
    data = open(path, "rb").read()
    assert data.startswith(b"%PDF-") and data.rstrip().endswith(b"%%EOF"), path
    pages = len(re.findall(rb"/Type\s*/Page\b", data))
    boxes = {tuple(round(float(x)) for x in m[1].split()[2:]) for m in re.finditer(rb"/MediaBox\s*\[([^\]]*)\]", data)}
    streams = []
    for m in re.finditer(rb"stream\r?\n", data):
        try:
            streams.append(zlib.decompressobj().decompress(data[m.end():]))
        except zlib.error:
            streams.append(data[m.end():data.find(b"endstream", m.end())])
    return pages, boxes, streams


def check(app):
    app.wait_text("Ready")

    def file(name):
        end = f"/{name}.pdf"
        line = app.wait_for(end, lambda: next((x for x in app.log if 'printed "' in x and x.endswith(end)), None))
        return line, read(line.split(" to ", 1)[1])

    def printed(button, name, pages, size=(595, 842)):
        app.tap_text(button)
        app.wait_text("Print Options")
        app.tap_text("Print")
        app.wait_text(f"{name} printed: paper start finish")
        line, (count, boxes, streams) = file(name)
        app.expect(count == pages and boxes == {size}, f"{name}: {count} pages of {boxes}")
        app.expect(f"({pages} page" in line, line)
        app.expect(max(map(len, streams)) > 200, f"{name}: nothing on its pages")

    app.tap_text("Text")
    app.wait_text("Print Options")
    app.shot("options")
    app.tap_text("Cancel")
    app.wait_text("Cancelled")
    printed("Text", "Receipts", 3)  # 120 lines, some 41 on an A4 page between its margins
    printed("Letter", "Letter", 1)
    printed("Invoice", "Invoice", 2)
    printed("Picture", "Picture", 1, (842, 595))  # a wide picture turns its page
    printed("Screen", "Screen", 1)
    app.tap_text("PDF file")
    app.wait_text("Print Options")
    app.tap_text("Print")
    app.wait_text(re.compile("^File printed"))
    app.expect(file("File")[1][:2] == (5, {(420, 595)}), file("File")[1][:2])
    app.tap_text("Nothing")
    app.wait_text("UIPrintErrorDomain 2")

    # The other orientation, and a second file of the same name.
    app.tap_text("Letter")
    app.wait_text("Print Options")
    app.tap_text("Landscape")
    app.tap_text("Print")
    app.no_text("Print Options")
    app.expect(file("Letter 2")[1][:2] == (1, {(842, 595)}), file("Letter 2")[1][:2])

    app.tap_text("Choose printer")
    app.tap_text("Cancel")
    app.wait_text("No printer chosen")
    app.tap_text("Choose printer")
    app.tap_text("PDF")
    app.wait_text("Direct printed: paper start finish")
    app.expect(file("Direct")[1][0] == 1, "one page")

    app.tap_text("Share")
    app.wait_text("Copy")
    app.tap_text("Print")
    app.wait_text("Print Options")
    app.tap_text("Print")
    app.wait_text(re.compile("^Shared printed: .*via Print$"))
    app.expect(file("Shared")[1][0] == 1, "one page")
    app.tap_text("Make a PDF")
    app.wait_text("Made")
    made = read(file("File")[0].split(" to ", 1)[1].split("/Library/")[0] + "/Documents/Made.pdf")
    app.expect(made[:2] == (5, {(420, 595)}), made[:2])
    app.shot("made")
    app.expect(app.gaps() == GAPS, app.gaps() ^ GAPS)
