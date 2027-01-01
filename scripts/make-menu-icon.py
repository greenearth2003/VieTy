"""Writes Resources/VieTyMenuVT.pdf: the letters VT, black on clear, 16 x 16 pt."""
import pathlib
draw = (b"0 g "
        b"0.4 13 m 2.5 13 l 4.05 6.2 l 5.6 13 l 7.7 13 l 5.05 3 l 3.05 3 l h f "            # V
        b"8.7 13 m 15.7 13 l 15.7 11.2 l 13.15 11.2 l 13.15 3 l 11.25 3 l 11.25 11.2 l 8.7 11.2 l h f")  # T
objects = [
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 16 16] /Resources << >> /Contents 4 0 R >>",
    b"<< /Length %d >>\nstream\n%s\nendstream" % (len(draw), draw),
]
out, offsets = b"%PDF-1.4\n", []
for number, body in enumerate(objects, 1):
    offsets.append(len(out))
    out += b"%d 0 obj\n%s\nendobj\n" % (number, body)
start = len(out)
out += b"xref\n0 5\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % o for o in offsets)
out += b"trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % start
pathlib.Path(__file__).parent.parent.joinpath("Resources/VieTyMenuVT.pdf").write_bytes(out)
