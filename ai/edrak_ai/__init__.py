"""The AI package: interfaces, the registry of slots, and the stand-ins."""

import os

# The official build of ONNX Runtime sends events about its use to its maker. It reads this once, when it is loaded, so
# it must stand here, before any file of this package can load it. Nothing may turn it on again.
os.environ["ORT_DISABLE_TELEMETRY"] = "1"
