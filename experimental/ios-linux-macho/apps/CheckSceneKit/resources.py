"""A film to show on a material: that of CheckVideo."""
import pathlib
import shutil


def build(stage, *tools):
    shutil.copy(pathlib.Path(__file__).parent.parent / "CheckVideo/Resources/numbers.mp4", stage)
