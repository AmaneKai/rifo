"""Unit tests for the repository's Python developer tooling."""

from __future__ import annotations

import contextlib
import importlib.machinery
import importlib.util
import io
import os
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

from tools import app, crash, shell, standards


def load_dev_module():
    path = shell.ROOT / "dev"
    loader = importlib.machinery.SourceFileLoader("rifo_dev", str(path))
    spec = importlib.util.spec_from_loader("rifo_dev", loader)
    assert spec is not None
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class StandardsTests(unittest.TestCase):
    def check_source(self, source: str) -> list[str]:
        with tempfile.TemporaryDirectory() as tmp:
            path = pathlib.Path(tmp) / "Sample.swift"
            path.write_text(source, encoding="utf-8")
            return standards.file_violations(path)

    def test_multiline_strings_ignore_braces_but_scan_interpolation(self) -> None:
        source = (
            'func ok() {\n'
            '    let s = """\n'
            '    {{{{\n'
            '    \\(1 + 2)\n'
            '    }}}}\n'
            '    """\n'
            '    let raw = #"""\n'
            '    {{{{ \\#(1) }}}}\n'
            '    """#\n'
            '    _ = (s, raw)\n'
            '}\n'
        )
        self.assertEqual(self.check_source(source), [])

    def test_nested_block_comments_preserve_lines_and_ignore_braces(self) -> None:
        source = (
            "func ok() {\n"
            "    /* outer\n"
            "       /* inner { { { { */\n"
            "       still commented } } } }\n"
            "    */\n"
            "    if true {\n"
            "        print(1)\n"
            "    }\n"
            "}\n"
        )
        self.assertEqual(self.check_source(source), [])

    def test_default_closure_params_do_not_count_as_body_or_nesting(self) -> None:
        source = (
            "func make(\n"
            "    @Sendable builder: () -> Int = {\n"
            "        let value = 1\n"
            "        if value > 0 {\n"
            "            if value > 0 {\n"
            "                if value > 0 {\n"
            "                    return value\n"
            "                }\n"
            "            }\n"
            "        }\n"
            "        return 0\n"
            "    }\n"
            ") -> Int {\n"
            "    if true {\n"
            "        return builder()\n"
            "    }\n"
            "    return 0\n"
            "}\n"
        )
        self.assertEqual(self.check_source(source), [])

    def test_bodyless_protocol_methods_before_brace_members(self) -> None:
        source = (
            "protocol Widget {\n"
            "    func render(onUpdate: () -> Void = {})\n"
            "    var title: String { get }\n"
            "    init(count: Int)\n"
            "    @MainActor var ready: Bool { get }\n"
            "    subscript(index: Int) -> Int { get }\n"
            "    func reset()\n"
            "    static var shared: Int { get }\n"
            "}\n"
        )
        self.assertEqual(self.check_source(source), [])

    def test_deinit_generic_init_subscript_and_operator_func_are_checked(self) -> None:
        deep_body = (
            "    if true {\n"
            "        if true {\n"
            "            if true {\n"
            "                if true {\n"
            "                    print(1)\n"
            "                }\n"
            "            }\n"
            "        }\n"
            "    }\n"
        )
        for decl in (
            "deinit {",
            "init<T>(value: T) {",
            "init?<T>(maybe: T) {",
            "subscript<T: Hashable>(key: T) -> Int {",
            "static func == (lhs: Box, rhs: Box) -> Bool {",
        ):
            with self.subTest(decl=decl):
                violations = self.check_source(f"{decl}\n{deep_body}}}\n")
                self.assertEqual(len(violations), 1)
                self.assertIn("nesting 4 (max 3)", violations[0])

    def test_crlf_strips_carriage_return_before_measuring_line_length(self) -> None:
        ok_line = "x" * 100
        long_line = "y" * 101
        with tempfile.TemporaryDirectory() as tmp:
            path = pathlib.Path(tmp) / "CRLF.swift"
            path.write_bytes(f"// {ok_line[3:]}\r\n".encode("utf-8"))
            self.assertEqual(standards.file_violations(path), [])

            with mock.patch.object(pathlib.Path, "read_text", return_value=f"{ok_line}\r\n"):
                self.assertEqual(standards.file_violations(path), [])

            with mock.patch.object(pathlib.Path, "read_text", return_value=f"{long_line}\r\n"):
                violations = standards.file_violations(path)
                self.assertEqual(len(violations), 1)
                self.assertIn("101 characters (max 100)", violations[0])

    def test_function_exceeding_100_lines_and_3_nesting_limits(self) -> None:
        long_lines = "\n".join("    _ = 1" for _ in range(100))
        violations = self.check_source(f"func tooLong() {{\n{long_lines}\n}}\n")
        self.assertEqual(len(violations), 1)
        self.assertIn("102 lines (max 100)", violations[0])

        ok_nesting = "func ok() {\n    if true {\n        if true {\n            if true {}\n        }\n    }\n}\n"
        self.assertEqual(self.check_source(ok_nesting), [])

        too_deep = (
            "func deep() {\n"
            "    if true {\n"
            "        if true {\n"
            "            if true {\n"
            "                if true {}\n"
            "            }\n"
            "        }\n"
            "    }\n"
            "}\n"
        )
        deep_violations = self.check_source(too_deep)
        self.assertEqual(len(deep_violations), 1)
        self.assertIn("nesting 4 (max 3)", deep_violations[0])


class CrashTests(unittest.TestCase):
    def test_show_falls_back_to_rotated_backup(self) -> None:
        trace = (
            "recent log line\n"
            f"{crash.HEADER} ===\n"
            "0   rifo   0x0000000100001004 $s4rifo3fooyyF + 4\n"
            f"{crash.FOOTER}\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            log = root / "rifo.log"
            backup = root / "rifo.log.1"
            symbols = root / "rifo"
            log.write_text("clean startup\n", encoding="utf-8")
            backup.write_text(trace, encoding="utf-8")

            stdout = io.StringIO()
            with (
                mock.patch.object(crash, "symbol_addresses", return_value={"$s4rifo3fooyyF": 0x100001000}),
                mock.patch.object(crash, "lookup_sources", return_value={"0x100001003": "(Foo.swift:12)"}),
                mock.patch.object(shell, "output", return_value=""),
                contextlib.redirect_stdout(stdout),
            ):
                code = crash.show(log, symbols)
            self.assertEqual(code, 0)
            self.assertIn("Foo.swift:12", stdout.getvalue())

            backup.unlink()
            empty_out = io.StringIO()
            with contextlib.redirect_stdout(empty_out):
                code = crash.show(log, symbols)
            self.assertEqual(code, 0)
            self.assertIn(f"no crash in {log}", empty_out.getvalue())

    def test_symbol_addresses_resolves_dsym_and_filters_text_symbols(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            dsym = pathlib.Path(tmp) / "rifo.dSYM"
            dwarf = dsym / "Contents" / "Resources" / "DWARF"
            dwarf.mkdir(parents=True)
            binary = dwarf / "rifo"
            binary.write_bytes(b"")

            nm_output = "\n".join(
                [
                    "0000000100002000 T _$s4rifo3fooyyF",
                    "0000000100050000 d _$s4rifo3fooyyF",
                    "0000000100003000 t _$s4rifo3baryyF",
                    "0000000100060000 s _$s4rifo3baryyF",
                    "                 U _malloc",
                ]
            )
            with mock.patch.object(shell, "output", return_value=nm_output) as mocked:
                addresses = crash.symbol_addresses(dsym)

            mocked.assert_called_once_with("nm", binary)
            self.assertEqual(
                addresses,
                {
                    "$s4rifo3fooyyF": 0x100002000,
                    "$s4rifo3baryyF": 0x100003000,
                },
            )

            # Fallback to the first file in Contents/Resources/DWARF when stem differs.
            binary.rename(dwarf / "RifoBinary")
            with mock.patch.object(shell, "output", return_value="") as mocked:
                crash.symbol_addresses(dsym)
            mocked.assert_called_once_with("nm", dwarf / "RifoBinary")

    def test_frame_address_offset_zero_vs_positive(self) -> None:
        addresses = {"$s4rifo3fooyyF": 0x100001000}
        self.assertEqual(
            crash.frame_address("0   rifo   0x0000000100001000 $s4rifo3fooyyF + 0", addresses),
            "0x100001000",
        )
        self.assertEqual(
            crash.frame_address("1   rifo   0x0000000100001010 $s4rifo3fooyyF + 16", addresses),
            "0x10000100f",
        )
        self.assertIsNone(
            crash.frame_address("2   rifo   0x0000000100001010 $sUnknown + 4", addresses)
        )

    def test_lookup_sources_falls_back_when_batch_length_mismatches(self) -> None:
        symbols = pathlib.Path("/tmp/rifo")
        targets = ["0x100001000", "0x100002000"]
        responses = [
            "warning line\nfoo (in rifo) (Foo.swift:10)\nbar (in rifo) (Bar.swift:20)\n",
            "foo (in rifo) (Foo.swift:10)\n",
            "bar (in rifo) (Bar.swift:20)\n",
        ]
        with mock.patch.object(shell, "output", side_effect=responses) as mocked:
            sources = crash.lookup_sources(symbols, targets)

        self.assertEqual(
            sources,
            {
                "0x100001000": "(Foo.swift:10)",
                "0x100002000": "(Bar.swift:20)",
            },
        )
        self.assertEqual(mocked.call_count, 3)

        # Single target with extra diagnostic lines still extracts source without extra calls.
        with mock.patch.object(
            shell, "output", return_value="warning\nfoo (in rifo) (Foo.swift:10)\n"
        ) as single_mock:
            self.assertEqual(
                crash.lookup_sources(symbols, ["0x100001000"]),
                {"0x100001000": "(Foo.swift:10)"},
            )
        single_mock.assert_called_once()


class AppTests(unittest.TestCase):
    def test_install_stops_before_replacing_bundle_symbols_and_agent(self) -> None:
        events: list[str] = []
        with (
            mock.patch.object(app, "package", side_effect=lambda _: events.append("package")),
            mock.patch.object(app, "stop", side_effect=lambda: events.append("stop")),
            mock.patch.object(
                app, "replace_tree", side_effect=lambda _, dst: events.append(f"replace:{dst}")
            ),
            mock.patch.object(app, "link_command", side_effect=lambda: events.append("link")),
            mock.patch.object(app, "write_agent", side_effect=lambda: events.append("agent")),
            mock.patch.object(app, "start", side_effect=lambda: events.append("start")),
            contextlib.redirect_stdout(io.StringIO()),
        ):
            app.install()

        self.assertEqual(
            events,
            [
                "package",
                "stop",
                f"replace:{app.APP}",
                f"replace:{app.SYMBOLS}",
                "link",
                "agent",
                "start",
            ],
        )

    def test_install_aborts_before_replacing_if_stop_fails(self) -> None:
        with (
            mock.patch.object(app, "package"),
            mock.patch.object(app, "stop", side_effect=RuntimeError("still running")),
            mock.patch.object(app, "replace_tree") as replace_mock,
            mock.patch.object(app, "link_command") as link_mock,
            mock.patch.object(app, "write_agent") as agent_mock,
            mock.patch.object(app, "start") as start_mock,
        ):
            with self.assertRaises(RuntimeError):
                app.install()
        replace_mock.assert_not_called()
        link_mock.assert_not_called()
        agent_mock.assert_not_called()
        start_mock.assert_not_called()

    def test_wait_for_exit_timeout_and_uid_scoped_pgrep(self) -> None:
        uid = str(os.getuid())
        with (
            mock.patch.object(app, "EXIT_WAIT_STEPS", 2),
            mock.patch.object(app, "EXIT_WAIT_STEP", 0.01),
            mock.patch.object(shell, "output", return_value="123\n456\n") as pgrep_mock,
            mock.patch("time.sleep"),
        ):
            with self.assertRaises(RuntimeError) as ctx:
                app.wait_for_exit()
        self.assertIn("123, 456", str(ctx.exception))
        pgrep_mock.assert_called_with("pgrep", "-u", uid, "-x", "rifo")

    def test_stop_uses_uid_scoped_pkill(self) -> None:
        uid = str(os.getuid())
        with (
            mock.patch("subprocess.run") as run_mock,
            mock.patch.object(app, "wait_for_exit") as wait_mock,
        ):
            app.stop()
        run_mock.assert_any_call(
            ["launchctl", "bootout", f"gui/{uid}/{app.LABEL}"], capture_output=True
        )
        run_mock.assert_any_call(["pkill", "-u", uid, "-x", "rifo"], capture_output=True)
        wait_mock.assert_called_once()

    def test_replace_tree_removes_existing_without_ignoring_errors(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            src = root / "src"
            dst = root / "dst"
            src.mkdir()
            dst.mkdir()
            (dst / "old.txt").write_text("old", encoding="utf-8")

            def ditto(_, __, copy) -> None:
                copy.mkdir()

            with mock.patch.object(shell, "run", side_effect=ditto) as run_mock:
                app.replace_tree(src, dst)
            self.assertTrue(dst.exists())
            self.assertFalse((dst / "old.txt").exists())
            run_mock.assert_called_once_with("ditto", src, root / "dst.new")

            with (
                mock.patch.object(shell, "run", side_effect=ditto),
                mock.patch("shutil.rmtree", side_effect=PermissionError("denied")),
                self.assertRaises(PermissionError),
            ):
                app.replace_tree(src, dst)


class DevCliTests(unittest.TestCase):
    def test_parse_arguments_commands_and_test_passthrough(self) -> None:
        dev = load_dev_module()
        with mock.patch.object(sys, "argv", ["./dev", "check"]):
            opts = dev.parse_arguments()
        self.assertEqual(opts.command, "check")
        self.assertEqual(opts.swift_arguments, [])

        with mock.patch.object(sys, "argv", ["./dev", "test", "--filter", "TabModelTests"]):
            opts = dev.parse_arguments()
        self.assertEqual(opts.command, "test")
        self.assertEqual(opts.swift_arguments, ["--filter", "TabModelTests"])

        with (
            mock.patch.object(sys, "argv", ["./dev", "check", "--bogus"]),
            contextlib.redirect_stderr(io.StringIO()),
        ):
            with self.assertRaises(SystemExit) as ctx:
                dev.parse_arguments()
            self.assertEqual(ctx.exception.code, 2)

    def test_main_returns_1_on_runtime_error_and_os_error(self) -> None:
        dev = load_dev_module()
        for error in (RuntimeError("stop failed"), OSError("permission denied")):
            with self.subTest(error=type(error).__name__):
                fake_opts = mock.Mock()
                fake_opts.run.side_effect = error
                stderr = io.StringIO()
                with (
                    mock.patch.object(dev, "parse_arguments", return_value=fake_opts),
                    contextlib.redirect_stderr(stderr),
                ):
                    code = dev.main()
                self.assertEqual(code, 1)
                self.assertIn(str(error), stderr.getvalue())


class InstallTests(unittest.TestCase):
    def test_a_failed_copy_starts_the_old_copy_again(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            present = pathlib.Path(tmp) / "present"
            present.touch()
            with (
                mock.patch.object(app, "package"),
                mock.patch.object(app, "stop"),
                mock.patch.object(app, "start") as start,
                mock.patch.object(app, "replace_tree", side_effect=OSError("full")),
                mock.patch.object(app, "AGENT", present),
                mock.patch.object(app, "BINARY", present),
                self.assertRaises(OSError),
            ):
                app.install()
            start.assert_called_once_with()

    def test_a_failed_copy_leaves_the_old_tree_whole(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            destination = pathlib.Path(tmp) / "Rifo.app"
            destination.mkdir()
            (destination / "old").touch()
            with (
                mock.patch.object(shell, "run", side_effect=RuntimeError("full")),
                self.assertRaises(RuntimeError),
            ):
                app.replace_tree(pathlib.Path(tmp) / "new", destination)
            self.assertTrue((destination / "old").exists())


if __name__ == "__main__":
    unittest.main()
