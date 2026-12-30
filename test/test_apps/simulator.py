# Copyright 2026 EPFL
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

import os
import re
import signal
import subprocess

from bcolors import BColors


class SimResult:
    """
    Possible simulation results.
    """

    PASSED = "Passed"
    FAILED = "Failed"
    TIMED_OUT = "Timed out"
    SKIPPED = "Skipped"


class Simulator:
    """
    Represents a simulator.
    """

    def __init__(self, name: str, success_pattern: str):
        """
        Constructor for Simulator.

        :param str name: The name of the simulator.
        :param str success_pattern: The pattern that the simulator prints only when the program
            returns 0. For example, "Exit code: 0".
        """
        self.name = name
        self.success_pattern = success_pattern

    def build(self, dry_run=False, verbose=True):
        """
        Build the simulator model.
        """
        if verbose:
            print(
                BColors.OKBLUE + f"Generating {self.name} model..." + BColors.ENDC,
                flush=True,
            )

        if dry_run:
            if verbose:
                print(
                    BColors.OKCYAN + f"[DRY RUN] make {self.name}-build" + BColors.ENDC,
                    flush=True,
                )
            return

        try:
            _ = subprocess.run(
                ["make", f"{self.name}-build"], capture_output=True, check=True
            )
        except subprocess.CalledProcessError as exc:
            print(BColors.FAIL + f"Error building {self.name} model." + BColors.ENDC)
            # The build targets redirect the errors of the tools to stdout
            print(exc.stdout.decode("utf-8", errors="replace"))
            print(exc.stderr.decode("utf-8", errors="replace"), flush=True)
            exit(1)
        else:
            print(
                BColors.OKGREEN
                + f"Generated {self.name} model successfully."
                + BColors.ENDC,
                flush=True,
            )

    def run_app(
        self, an_app, linker, simulation_timeout, dry_run=False, verbose=True
    ):
        """
        Runs an_app with the simulator. Checks if it times out. Outputs if it finishes with errors or
        without.

        :param Application an_app: The application to run.
        :param str linker: The linker (memory layout) the application was compiled with.
        :param int simulation_timeout: The timeout for the simulation in seconds.
        :param bool dry_run: If True, only print the simulation command without executing it.
        :param bool verbose: If True, print detailed messages about the simulation process.

        :return: SimResult for the simulation of an_app.
        """
        # The testbench picks the memory to preload from the name of the ELF
        binary = os.path.abspath(f"sw/build/main.{linker}.elf")
        command = ["make", f"{self.name}-run", "VCD_MODE=0", f"BINARY={binary}"]

        if verbose:
            print(
                BColors.OKBLUE
                + f"Running {an_app.name} ({linker}) with {self.name}..."
                + BColors.ENDC,
                flush=True,
            )

        if dry_run:
            if verbose:
                print(
                    BColors.OKCYAN + f"[DRY RUN] {' '.join(command)}" + BColors.ENDC,
                    flush=True,
                )
            return SimResult.PASSED

        # Run in a new process group: killing only make would leave the simulator
        #   running, holding its license and writing in the build folder
        process = subprocess.Popen(
            command,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            start_new_session=True,
        )
        try:
            stdout, _ = process.communicate(timeout=simulation_timeout)
        except BaseException as exc:
            os.killpg(process.pid, signal.SIGKILL)
            process.communicate()
            if not isinstance(exc, subprocess.TimeoutExpired):
                raise
            print(
                BColors.FAIL
                + f"Simulation of {an_app.name} ({linker}) with {self.name} timed out."
                + BColors.ENDC,
                flush=True,
            )
            return SimResult.TIMED_OUT
        else:
            output = stdout.decode("utf-8", errors="replace")
            if re.search(self.success_pattern, output):
                if verbose:
                    print(
                        BColors.OKGREEN
                        + f"Ran {an_app.name} ({linker}) with {self.name} successfully."
                        + BColors.ENDC,
                        flush=True,
                    )
                return SimResult.PASSED
            else:
                print(
                    BColors.FAIL
                    + f"Simulation of {an_app.name} ({linker}) with {self.name} failed."
                    + BColors.ENDC
                )
                print(BColors.FAIL + output + BColors.ENDC)
                return SimResult.FAILED
