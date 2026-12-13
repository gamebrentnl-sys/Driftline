"""send.py - concatenate the hero scripts (docstrings and __main__ blocks
stripped) into one Blender MCP payload: python tools/hero/send.py > payload.py"""

import ast
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = ["wall_hero.py", "preview_scene.py", "bake_hero.py", "export_hero.py", "run_wall.py"]


def strip(path):
    tree = ast.parse(open(path).read())
    for node in ast.walk(tree):
        body = getattr(node, "body", None)
        if isinstance(node, (ast.FunctionDef, ast.Module)) and body and isinstance(body[0], ast.Expr) and isinstance(getattr(body[0], "value", None), ast.Constant) and isinstance(body[0].value.value, str):
            node.body = body[1:] or [ast.Pass()]
    tree.body = [n for n in tree.body if not (isinstance(n, ast.If) and "__name__" in ast.unparse(n.test))]
    return ast.unparse(tree)


if __name__ == "__main__":
    files = sys.argv[1:] or FILES
    print("\n".join(strip(os.path.join(HERE, f)) for f in files))
