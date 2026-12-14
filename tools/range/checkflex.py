"""Check the specific 25-frame left-hand gesture sampled by gloveframes."""
import json
from pathlib import Path
import sys

import numpy as np


def read(path):
    data = json.loads(Path(path).read_text())
    frames = np.asarray(data["frames"])
    assert frames.shape == (25, len(data["vertices"]), 3)
    assert np.isfinite(frames).all()
    return data, frames


def check_normals(data, frames):
    faces = np.asarray(data["faces"]).reshape(-1, 3) - 1
    assert faces.min() == 0 and faces.max() == len(data["vertices"]) - 1
    a, b, c = frames[:, faces].transpose(2, 0, 1, 3)
    normals = np.cross(b - a, c - a)
    lengths = np.linalg.norm(normals, axis=2)
    assert lengths.min() > 0, "collapsed triangle"
    normals /= lengths[..., None]
    dot = (normals * normals[0]).sum(axis=2)
    count = (dot.min(axis=0) <= 0).sum()
    print("Faces turning at least 90 degrees from first pose", count)
    return count


def travel(frames, ids):
    centers = frames[:, ids].mean(axis=1)
    return np.linalg.norm(centers - centers[0], axis=1).max()


def main():
    current, frames = read(sys.argv[1])
    assert check_normals(current, frames) == 0, "inspect joint folds"
    source, reference = current, None
    if len(sys.argv) > 2:
        # This comparison assumes the same FBX vertex order before edge splits.
        source, reference = read(sys.argv[2])
        check_normals(source, reference)
    for bone, minimum in zip((3, 6, 9, 12, 15), (.08, .10, .09, .065, .01)):
        ids = [i for i, row in enumerate(source["vertices"])
               if len(row) > 4 and max(zip(row[5::2], row[4::2]))[1] == bone]
        distance = travel(frames, ids)
        assert distance > minimum, "limited fingertip movement"
        print("Distal bone", bone, "travel", round(distance, 5))
        if reference is not None:
            ratio = distance / travel(reference, ids)
            print("Relative travel", round(ratio, 4))
            assert .9 < ratio < 1.1, "gesture range changed"


if __name__ == "__main__":
    main()
