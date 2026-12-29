# Copyright 2026 Politecnico di Torino
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Description: CI configuration for X-ALP: the default one (soc.py) with a
# second serial link, so that the multi-link generation is built and tested.

import importlib.util
import pathlib

from peripherals.user_peripherals import SerialLink

# mcu_gen loads configurations by path, so soc.py is not importable by name.
_spec = importlib.util.spec_from_file_location(
    "configs._soc", pathlib.Path(__file__).with_name("soc.py")
)
_soc = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_soc)


def config():
    soc = _soc.config()
    soc.get_domains()[0].add_peripheral(SerialLink(index=1))
    return soc
