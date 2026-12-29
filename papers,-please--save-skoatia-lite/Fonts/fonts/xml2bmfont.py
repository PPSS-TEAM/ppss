import struct
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def read_png_size(png_path: Path) -> tuple[int, int]:
	with png_path.open("rb") as f:
		header = f.read(24)
	if len(header) < 24 or header[:8] != b"\x89PNG\r\n\x1a\n":
		raise ValueError(f"Не похоже на PNG: {png_path}")
	return struct.unpack(">II", header[16:24])


def convert_xml_bmfont(fnt_path: Path) -> None:
	tree = ET.parse(fnt_path)
	root = tree.getroot()
	if root.tag != "font":
		raise ValueError("Это не XML-файл BMFont (корневой тег не <font>).")

	info = root.find("info")
	common = root.find("common")
	pages = root.findall("./pages/page")
	chars = root.findall("./chars/char")
	kernings = root.findall("./kernings/kerning")

	face = info.attrib.get("face", fnt_path.stem) if info is not None else fnt_path.stem
	size = int(info.attrib.get("size", 8)) if info is not None else 8
	line_h = int(common.attrib.get("lineHeight", size)) if common is not None else size
	base = int(common.attrib.get("base", line_h)) if common is not None else line_h

	page_lines = []
	scale_w, scale_h = 256, 256
	for i, p in enumerate(pages):
		pid = int(p.attrib.get("id", i))
		png_name = p.attrib.get("file", f"{fnt_path.stem}.png")
		png_path = fnt_path.parent / png_name
		if not png_path.exists():
			fallback = fnt_path.with_suffix(".png")
			if fallback.exists():
				print(f"[!] {png_name} не найден, подставляю {fallback.name}")
				png_name = fallback.name
				png_path = fallback
			else:
				print(f"[!] ВНИМАНИЕ: PNG не найден рядом с файлом: {png_name}")
		if png_path.exists() and i == 0:
			scale_w, scale_h = read_png_size(png_path)
		page_lines.append(f'page id={pid} file="{png_name}"')

	cyrillic_count = 0
	char_lines = []
	for c in chars:
		a = c.attrib
		cid = int(a.get("id", 0))
		if 0x0400 <= cid <= 0x04FF:
			cyrillic_count += 1
		char_lines.append(
			f"char id={cid} x={int(a.get('x', 0))} y={int(a.get('y', 0))} "
			f"width={int(a.get('width', 0))} height={int(a.get('height', 0))} "
			f"xoffset={int(a.get('xoffset', 0))} yoffset={int(a.get('yoffset', 0))} "
			f"xadvance={int(a.get('xadvance', 0))} page={int(a.get('page', 0))} chnl=15"
		)

	out_lines = [
		f'info face="{face}" size={size} bold=0 italic=0 charset="" unicode=1 '
		f"stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=0",
		f"common lineHeight={line_h} base={base} scaleW={scale_w} scaleH={scale_h} "
		f"pages={len(pages)} packed=0",
		*page_lines,
		f"chars count={len(char_lines)}",
		*char_lines,
		f"kernings count={len(kernings)}",
	]
	for k in kernings:
		a = k.attrib
		out_lines.append(
			f"kerning first={a.get('first', 0)} second={a.get('second', 0)} amount={a.get('amount', 0)}"
		)

	out_path = fnt_path.with_name(f"{fnt_path.stem}_txt.fnt")
	out_path.write_text("\n".join(out_lines) + "\n", encoding="utf-8")
	print(f"[OK] {out_path.name} (глифов: {len(char_lines)}, кириллицы: {cyrillic_count}, атлас: {scale_w}x{scale_h})")


if __name__ == "__main__":
	if len(sys.argv) < 2:
		print("Запуск: python xml2bmfont.py файл.fnt")
		sys.exit(1)
	for arg in sys.argv[1:]:
		convert_xml_bmfont(Path(arg))