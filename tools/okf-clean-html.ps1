#!/usr/bin/env python3
"""macOS-compatible equivalent of okf-clean-html.ps1."""

import argparse
import html as html_module
import re
from html.parser import HTMLParser
from pathlib import Path


VOID_ELEMENTS = {
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
    "meta", "param", "source", "track", "wbr",
}


class Node:
    def __init__(self, tag="", attrs=None, parent=None, text=""):
        self.tag = tag.lower() if tag else ""
        self.attrs = dict(attrs or [])
        self.parent = parent
        self.children = []
        self.text = text

    def attr(self, name):
        return self.attrs.get(name, "")

    def descendants(self, tag):
        wanted = tag.lower()
        found = []
        for child in self.children:
            if child.tag == wanted:
                found.append(child)
            found.extend(child.descendants(wanted))
        return found

    def inner_text(self):
        if not self.tag:
            return self.text
        parts = []
        for child in self.children:
            parts.append(child.inner_text())
            if child.tag in {"br", "p", "div", "li", "tr", "h1", "h2", "h3", "h4", "h5", "h6"}:
                parts.append(" ")
        return "".join(parts)

    def _start_tag(self):
        attrs = "".join(
            f' {name}="{html_module.escape(value if value is not None else "", quote=True)}"'
            for name, value in self.attrs.items()
        )
        return f"<{self.tag}{attrs}>"

    def outer_html(self):
        if not self.tag:
            return html_module.escape(self.text, quote=False)
        start = self._start_tag()
        if self.tag in VOID_ELEMENTS:
            return start
        return start + "".join(child.outer_html() for child in self.children) + f"</{self.tag}>"

    def inner_html(self):
        return "".join(child.outer_html() for child in self.children)


class DOMParser(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = Node("document")
        self.stack = [self.root]

    def handle_starttag(self, tag, attrs):
        node = Node(tag, attrs, self.stack[-1])
        self.stack[-1].children.append(node)
        if tag.lower() not in VOID_ELEMENTS:
            self.stack.append(node)

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if self.stack[-1].tag == tag.lower() and tag.lower() not in VOID_ELEMENTS:
            self.stack.pop()

    def handle_endtag(self, tag):
        wanted = tag.lower()
        for index in range(len(self.stack) - 1, 0, -1):
            if self.stack[index].tag == wanted:
                del self.stack[index:]
                return

    def handle_data(self, data):
        self.stack[-1].children.append(Node(parent=self.stack[-1], text=data))

    def handle_entityref(self, name):
        self.handle_data(html_module.unescape(f"&{name};"))

    def handle_charref(self, name):
        self.handle_data(html_module.unescape(f"&#{name};"))


def first_descendant(node, tag):
    if node.tag == tag:
        return node
    for child in node.children:
        result = first_descendant(child, tag)
        if result is not None:
            return result
    return None


def collapse_whitespace(value):
    return re.sub(r"\s+", " ", value).strip()


def clean_html(input_path, output_path):
    source = Path(input_path).read_text(encoding="utf-8-sig")

    footnotes_start = re.search(r'(?is)<hr[^>]*>\s*<a\s+name="foot1\)"', source)
    if footnotes_start:
        source = source[:footnotes_start.start()]

    source = re.sub(
        r'(?is)<sup[^>]*>\s*<a[^>]*href="#foot\d+%29"[^>]*>.*?</a>\s*</sup>',
        "",
        source,
    )
    source = re.sub(
        r'(?is)\bRef\.\s*<a[^>]*href="#@[^"]+"[^>]*>\s*\d+\)\s*</a>',
        "",
        source,
    )
    source = re.sub(
        r'(?is)<a[^>]*href="#@[^"]+"[^>]*>\s*\d+\)\s*</a>',
        "",
        source,
    )

    parser = DOMParser()
    parser.feed(source)
    body = first_descendant(parser.root, "body")
    output = []
    first_heading_emitted = False

    if body is not None:
        for node in body.children:
            if not node.tag:
                continue

            tag = node.tag.upper()
            if tag == "P":
                inner = node.inner_html()
                class_name = node.attr("class")
                node_id = node.attr("id")

                images = node.descendants("img")
                if images:
                    for image in images:
                        src = image.attr("src")
                        alt = image.attr("alt")
                        if not src.strip():
                            continue
                        if src.startswith("about:"):
                            src = src[6:]
                        if not alt.strip():
                            alt = src
                        output.extend([f"![{alt}]({src})", ""])
                    continue

                text = collapse_whitespace(node.inner_text())
                if not text:
                    continue
                text = re.sub(r"^\d+\)\s*", "", text)
                text = re.sub(r"(?<=\s)\d+\)(?=\s|$)", "", text)
                text = re.sub(r"\bRef\.\s*\d+\)", "", text)
                text = collapse_whitespace(text)
                if not text:
                    continue

                if re.match(r"^[\u2022\u00B7]\s*", text):
                    text = "- " + re.sub(r"^[\u2022\u00B7]\s*", "", text)
                elif class_name in {"CLASS_4", "CLASS_9"} and re.match(r"^-+\s*", text):
                    text = "- " + re.sub(r"^-+\s*", "", text)

                if (
                    not first_heading_emitted
                    and (
                        class_name == "CLASS_11"
                        or re.search(r"\.1$", node_id)
                        or re.search(r'size="\\\+1"', inner)
                    )
                ):
                    output.extend([f"# {text}", ""])
                    first_heading_emitted = True
                    continue

                if re.match(r"^Table\s+\d+:", text):
                    output.extend([f"### {text}", ""])
                    continue

                if re.match(r"^Figure\s+\d+:", text):
                    output.extend([f"### {text}", ""])
                    continue

                if re.search(r'size="\\\+1"', inner) or class_name == "CLASS_8":
                    output.extend([f"## {text}", ""])
                    continue

                output.extend([text, ""])
                continue

            if tag == "TABLE":
                table_html = node.outer_html()
                table_html = re.sub(
                    r'(?is)<sup[^>]*>\s*<a[^>]*href="#foot\d+%29"[^>]*>.*?</a>\s*</sup>',
                    "",
                    table_html,
                )
                output.extend([table_html, ""])

    final = "\n".join(output).strip() + "\n"
    Path(output_path).write_text(final, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("-InputHtmlPath", required=True)
    parser.add_argument("-OutputPath", required=True)
    args = parser.parse_args()
    clean_html(args.InputHtmlPath, args.OutputPath)


if __name__ == "__main__":
    main()
