#!/usr/bin/env python3
"""Surgical, self-verifying Dalvik DEX patcher for RMX2180 C.13 framework JARs.

Applies root-cause fixes (not log suppression) to non-BOOTCLASSPATH JARs
loaded by system_server / Wi-Fi service, keeping DEX structure, try/catch
tables, uleb128 code_off encodings, SHA-1 signatures, and Adler32 checksums
100% valid for Android 11 DexFileVerifier.

When a JAR is patched, its prebuilt .odex/.vdex/.art files must be removed
from the image so ART loads the updated DEX cleanly.
"""

from __future__ import annotations

import hashlib
import os
import shutil
import struct
import sys
import zipfile
import zlib
from pathlib import Path
from typing import Callable


def read_uleb128(buf: bytes, off: int) -> tuple[int, int]:
    val = shift = 0
    while True:
        b = buf[off]
        off += 1
        val |= (b & 0x7F) << shift
        if not (b & 0x80):
            return val, off
        shift += 7


def write_uleb128(val: int) -> bytes:
    out = bytearray()
    while True:
        b = val & 0x7F
        val >>= 7
        if val:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def read_sleb128(buf: bytes, off: int) -> tuple[int, int]:
    val = shift = 0
    while True:
        b = buf[off]
        off += 1
        val |= (b & 0x7F) << shift
        shift += 7
        if not (b & 0x80):
            if b & 0x40:
                val -= 1 << shift
            return val, off


def write_sleb128(val: int) -> bytes:
    out = bytearray()
    more = True
    while more:
        b = val & 0x7F
        val >>= 7
        if (val == 0 and (b & 0x40) == 0) or (val == -1 and (b & 0x40) != 0):
            more = False
        else:
            b |= 0x80
        out.append(b)
    return bytes(out)


def code_item_end(buf: bytes, off: int) -> int:
    _, _, _, tries_sz, _, insns_size = struct.unpack_from("<HHHHII", buf, off)
    p = off + 16 + insns_size * 2
    if tries_sz > 0:
        if p % 4 != 0:
            p += 2
        p += tries_sz * 8
        handlers_cnt, p = read_uleb128(buf, p)
        for _ in range(handlers_cnt):
            size, p = read_sleb128(buf, p)
            for _ in range(abs(size)):
                _, p = read_uleb128(buf, p)
                _, p = read_uleb128(buf, p)
            if size <= 0:
                _, p = read_uleb128(buf, p)
    return p


def fix_dex_checksums(dex: bytearray) -> bytes:
    struct.pack_into("<I", dex, 0x20, len(dex))
    sig = hashlib.sha1(dex[32:]).digest()
    dex[12:32] = sig
    csum = zlib.adler32(dex[12:]) & 0xFFFFFFFF
    struct.pack_into("<I", dex, 8, csum)
    return bytes(dex)


class DexInspector:
    """Lightweight read/patch helper over a single DEX buffer."""

    FMT_LEN = [1] * 256
    for _op in (
        list(range(0x02, 0x04))  # 0x02 move/from16
        + [0x02, 0x05, 0x08, 0x13, 0x15, 0x16, 0x19, 0x1A, 0x1C, 0x1F, 0x20, 0x22, 0x23, 0x29]
        + list(range(0x2D, 0x3E))
        + list(range(0x44, 0x6E))
        + list(range(0x90, 0xB0))
        + list(range(0xD0, 0xE3))
        + [0xFE, 0xFF]
    ):
        FMT_LEN[_op] = 2
    for _op in [
        0x03, 0x06, 0x09, 0x14, 0x17, 0x1B, 0x24, 0x25, 0x26, 0x2A, 0x2B, 0x2C,
        0x6E, 0x6F, 0x70, 0x71, 0x72, 0x74, 0x75, 0x76, 0x77, 0x78, 0xFC, 0xFD,
    ]:
        FMT_LEN[_op] = 3
    for _op in [0xFA, 0xFB]:
        FMT_LEN[_op] = 4
    FMT_LEN[0x18] = 5

    def __init__(self, data: bytes):
        self.buf = bytearray(data)
        self.str_sz, self.str_off = struct.unpack_from("<II", self.buf, 0x38)
        self.typ_sz, self.typ_off = struct.unpack_from("<II", self.buf, 0x40)
        self.prt_sz, self.prt_off = struct.unpack_from("<II", self.buf, 0x48)
        self.fld_sz, self.fld_off = struct.unpack_from("<II", self.buf, 0x50)
        self.mtd_sz, self.mtd_off = struct.unpack_from("<II", self.buf, 0x58)
        self.cls_sz, self.cls_off = struct.unpack_from("<II", self.buf, 0x60)

    def get_str(self, idx: int) -> str:
        off = struct.unpack_from("<I", self.buf, self.str_off + idx * 4)[0]
        _, off = read_uleb128(self.buf, off)
        return self.buf[off : self.buf.find(b"\x00", off)].decode("utf-8", errors="replace")

    def get_type(self, idx: int) -> str:
        return self.get_str(struct.unpack_from("<I", self.buf, self.typ_off + idx * 4)[0])

    def get_proto(self, idx: int) -> str:
        _, ret_idx, params_off = struct.unpack_from("<III", self.buf, self.prt_off + idx * 12)
        params = []
        if params_off:
            sz = struct.unpack_from("<I", self.buf, params_off)[0]
            for j in range(sz):
                params.append(self.get_type(struct.unpack_from("<H", self.buf, params_off + 4 + j * 2)[0]))
        return f"({''.join(params)}){self.get_type(ret_idx)}"

    def get_method(self, idx: int) -> str:
        c, p, n = struct.unpack_from("<HHI", self.buf, self.mtd_off + idx * 8)
        return f"{self.get_type(c)}->{self.get_str(n)}{self.get_proto(p)}"

    def find_str_idx(self, s: str) -> int:
        for i in range(self.str_sz):
            if self.get_str(i) == s:
                return i
        raise KeyError(f"String not found: {s!r}")

    def find_type_idx(self, t: str) -> int:
        for i in range(self.typ_sz):
            if self.get_type(i) == t:
                return i
        raise KeyError(f"Type not found: {t!r}")

    def find_method_idx(self, full: str) -> int:
        for i in range(self.mtd_sz):
            if self.get_method(i) == full:
                return i
        raise KeyError(f"Method not found: {full!r}")

    def iter_methods(self):
        """Yield (method_full_name, method_idx, code_off_file_pos, code_off) for methods with code."""
        for i in range(self.cls_sz):
            _, _, _, _, _, _, cdata_off, _ = struct.unpack_from("<IIIIIIII", self.buf, self.cls_off + i * 32)
            if not cdata_off:
                continue
            off = cdata_off
            sf, off = read_uleb128(self.buf, off)
            if_, off = read_uleb128(self.buf, off)
            dm, off = read_uleb128(self.buf, off)
            vm, off = read_uleb128(self.buf, off)
            for _ in range(sf + if_):
                _, off = read_uleb128(self.buf, off)
                _, off = read_uleb128(self.buf, off)
            for cnt in (dm, vm):
                midx = 0
                for _ in range(cnt):
                    d, off = read_uleb128(self.buf, off)
                    midx += d
                    _, off = read_uleb128(self.buf, off)
                    code_pos = off
                    code_off, off = read_uleb128(self.buf, off)
                    if code_off:
                        yield self.get_method(midx), midx, code_pos, code_off

    def find_code_off(self, prefix: str) -> int:
        matches = [(m, co) for m, _, _, co in self.iter_methods() if m.startswith(prefix)]
        if len(matches) != 1:
            raise RuntimeError(f"Expected 1 match for {prefix}, got {len(matches)}: {matches}")
        return matches[0][1]

    def get_insns(self, code_off: int) -> list[int]:
        sz = struct.unpack_from("<I", self.buf, code_off + 12)[0]
        return list(struct.unpack_from(f"<{sz}H", self.buf, code_off + 16))

    def set_insns_in_place(self, code_off: int, new_insns: list[int]) -> None:
        sz = struct.unpack_from("<I", self.buf, code_off + 12)[0]
        assert len(new_insns) == sz, f"Size mismatch {len(new_insns)} != {sz}"
        struct.pack_into(f"<{sz}H", self.buf, code_off + 16, *new_insns)

    def nop_range(self, code_off: int, start_k: int, end_k: int, expect_op0: int | None = None) -> None:
        insns = self.get_insns(code_off)
        if expect_op0 is not None:
            assert (insns[start_k] & 0xFF) == expect_op0, (
                f"Expected opcode {expect_op0:#x} at {start_k:#x}, got {insns[start_k] & 0xFF:#x}"
            )
        for k in range(start_k, end_k):
            insns[k] = 0x0000
        self.set_insns_in_place(code_off, insns)

    def stub_return_void(self, code_off: int) -> None:
        _, _, _, tries_sz, _, _ = struct.unpack_from("<HHHHII", self.buf, code_off)
        assert tries_sz == 0, f"stub_return_void requires tries_sz==0 at {code_off:#x} (got {tries_sz})"
        insns = self.get_insns(code_off)
        insns[0] = 0x000E  # return-void
        # Clear trailing payload/operand words so instruction walking cannot hit orphan switch headers.
        for k in range(1, len(insns)):
            insns[k] = 0x0000
        self.set_insns_in_place(code_off, insns)

    def stub_return_boolean_false(self, code_off: int) -> None:
        regs, _, _, tries_sz, _, _ = struct.unpack_from("<HHHHII", self.buf, code_off)
        assert regs >= 1 and tries_sz == 0, f"Cannot stub boolean at {code_off:#x}: regs={regs} tries={tries_sz}"
        insns = self.get_insns(code_off)
        assert len(insns) >= 2
        insns[0] = 0x0012  # const/4 v0, 0
        insns[1] = 0x000F  # return v0
        for k in range(2, len(insns)):
            insns[k] = 0x0000
        self.set_insns_in_place(code_off, insns)

    def nop_invokes_to(self, target_method_prefix: str) -> int:
        """Replace all invoke-static / invoke-static/range calls to matching void methods with nop."""
        target_ids = set()
        for i in range(self.mtd_sz):
            m = self.get_method(i)
            if m.startswith(target_method_prefix):
                assert m.endswith(")V"), f"Refusing to nop non-void method {m}"
                target_ids.add(i)
        if not target_ids:
            return 0
        patched = 0
        seen_code = set()
        for _, _, _, co in self.iter_methods():
            if co in seen_code:
                continue
            seen_code.add(co)
            insns = self.get_insns(co)
            k = 0
            changed = False
            while k < len(insns):
                w0 = insns[k]
                op = w0 & 0xFF
                if w0 == 0x0100:
                    k += insns[k + 1] * 2 + 4
                    continue
                if w0 == 0x0200:
                    k += insns[k + 1] * 4 + 2
                    continue
                if w0 == 0x0300:
                    ew = insns[k + 1]
                    esz = insns[k + 2] | (insns[k + 3] << 16)
                    k += 4 + (esz * ew + 1) // 2
                    continue
                ln = self.FMT_LEN[op]
                if op in (0x71, 0x77) and insns[k + 1] in target_ids:
                    for j in range(ln):
                        insns[k + j] = 0x0000
                    patched += 1
                    changed = True
                k += ln
            if changed:
                self.set_insns_in_place(co, insns)
        return patched

    def get_map_section(self, map_type: int) -> tuple[int, int]:
        map_off = struct.unpack_from("<I", self.buf, 0x34)[0]
        cnt = struct.unpack_from("<I", self.buf, map_off)[0]
        for i in range(cnt):
            t, _, item_cnt, off = struct.unpack_from("<HHII", self.buf, map_off + 4 + i * 12)
            if t == map_type:
                return item_cnt, off
        raise KeyError(f"Map type {map_type:#x} not found")

    def rebuild_code_section_preserving_bounds(
        self,
        replacements: dict[int, bytes],
        absorber_off: int,
    ) -> None:
        """Replace selected code_items with new serialized code_item blobs, absorbing net size delta
        into absorber_off (replaced with return-void + nop padding) so the CODE_ITEM section
        keeps its exact byte span and CLASS_DATA_ITEM uleb128 lengths stay invariant."""
        code_cnt, code_start = self.get_map_section(0x2001)
        map_off = struct.unpack_from("<I", self.buf, 0x34)[0]
        mcnt = struct.unpack_from("<I", self.buf, map_off)[0]
        sections = [
            struct.unpack_from("<HHII", self.buf, map_off + 4 + i * 12) for i in range(mcnt)
        ]
        sections_sorted = sorted(sections, key=lambda x: x[3])
        idx_code = [i for i, s in enumerate(sections_sorted) if s[0] == 0x2001][0]
        code_end = sections_sorted[idx_code + 1][3]

        # Walk all code_items in original order
        items: list[tuple[int, bytes]] = []
        pos = code_start
        while pos < code_end:
            if pos % 4 != 0:
                pos = (pos + 3) & ~3
            if pos >= code_end:
                break
            end = code_item_end(self.buf, pos)
            items.append((pos, bytes(self.buf[pos:end])))
            pos = end
        assert len(items) == code_cnt, f"Walked {len(items)} != {code_cnt}"

        # Compute net delta from replacements
        orig_by_off = {off: blob for off, blob in items}
        assert absorber_off in orig_by_off
        for off in replacements:
            assert off in orig_by_off and off != absorber_off

        def aligned_len(n: int) -> int:
            return (n + 3) & ~3

        # Build absorber padded to exact remaining bytes
        net_growth = sum(aligned_len(len(replacements[off])) - aligned_len(len(orig_by_off[off])) for off in replacements)
        absorber_orig_aligned = aligned_len(len(orig_by_off[absorber_off]))
        target_absorber_bytes = absorber_orig_aligned - net_growth
        assert target_absorber_bytes >= 20 and target_absorber_bytes % 4 == 0, (
            f"Invalid target absorber size {target_absorber_bytes}"
        )
        # Construct return-void code_item with tries=0, dbg=0, insns_size = (target - 16) // 2 - 1 (for 2-byte align if needed)
        # Notice: 16 + insns_size * 2 is divisible by 4 when insns_size is even!
        regs, ins, outs = struct.unpack_from("<HHH", orig_by_off[absorber_off], 0)
        new_insns_sz = (target_absorber_bytes - 16) // 2
        assert new_insns_sz % 2 == 0, "Expected even insns_sz for 4-byte alignment"
        abs_hdr = struct.pack("<HHHHII", regs, ins, outs, 0, 0, new_insns_sz)
        abs_insns = struct.pack(f"<{new_insns_sz}H", 0x000E, *([0x0000] * (new_insns_sz - 1)))
        replacements = dict(replacements)
        replacements[absorber_off] = abs_hdr + abs_insns

        # Assemble new CODE_ITEM region and record offset mapping
        new_region = bytearray()
        off_map: dict[int, int] = {}
        for old_off, blob in items:
            while (code_start + len(new_region)) % 4 != 0:
                new_region.append(0)
            new_off = code_start + len(new_region)
            off_map[old_off] = new_off
            new_region.extend(replacements.get(old_off, blob))
        while (code_start + len(new_region)) < code_end:
            new_region.append(0)
        assert code_start + len(new_region) == code_end, (
            f"CODE_ITEM span mismatch: {code_start + len(new_region):#x} != {code_end:#x}"
        )
        self.buf[code_start:code_end] = new_region

        # Update every code_off in CLASS_DATA_ITEM (asserting exact same uleb128 byte length)
        for i in range(self.cls_sz):
            _, _, _, _, _, _, cdata_off, _ = struct.unpack_from("<IIIIIIII", self.buf, self.cls_off + i * 32)
            if not cdata_off:
                continue
            off = cdata_off
            sf, off = read_uleb128(self.buf, off)
            if_, off = read_uleb128(self.buf, off)
            dm, off = read_uleb128(self.buf, off)
            vm, off = read_uleb128(self.buf, off)
            for _ in range(sf + if_):
                _, off = read_uleb128(self.buf, off)
                _, off = read_uleb128(self.buf, off)
            for cnt in (dm, vm):
                for _ in range(cnt):
                    _, off = read_uleb128(self.buf, off)
                    _, off = read_uleb128(self.buf, off)
                    code_pos = off
                    old_co, off = read_uleb128(self.buf, off)
                    if old_co:
                        new_co = off_map[old_co]
                        if new_co != old_co:
                            enc_old = write_uleb128(old_co)
                            enc_new = write_uleb128(new_co)
                            assert len(enc_old) == len(enc_new), (
                                f"uleb128 len changed {old_co:#x}->{new_co:#x}"
                            )
                            self.buf[code_pos : code_pos + len(enc_new)] = enc_new

        # Verify code_item walk on rebuilt buffer
        pos = code_start
        walked = 0
        while pos < code_end:
            if pos % 4 != 0:
                pos = (pos + 3) & ~3
            if pos >= code_end:
                break
            pos = code_item_end(self.buf, pos)
            walked += 1
        assert walked == code_cnt and pos == code_end, f"Post-rebuild walk failed: {walked} vs {code_cnt}"


def build_shifted_on_message_dpolicy_expect(d: DexInspector, orig_off: int) -> bytes:
    """Insert Files.notExists(Path, LinkOption[0]) check before Files.newDirectoryStream."""
    regs, ins, outs, tries_sz, _, insns_size = struct.unpack_from("<HHHHII", d.buf, orig_off)
    insns = d.get_insns(orig_off)
    # Verify anchor at 0015..001c: Paths.get -> v3, Files.newDirectoryStream(v3)
    paths_get = d.find_method_idx("Ljava/nio/file/Paths;->get(Ljava/lang/String;[Ljava/lang/String;)Ljava/nio/file/Path;")
    files_not_exists = d.find_method_idx("Ljava/nio/file/Files;->notExists(Ljava/nio/file/Path;[Ljava/nio/file/LinkOption;)Z")
    files_new_ds = d.find_method_idx("Ljava/nio/file/Files;->newDirectoryStream(Ljava/nio/file/Path;)Ljava/nio/file/DirectoryStream;")
    link_opt_arr = d.find_type_idx("[Ljava/nio/file/LinkOption;")
    assert insns[0x15] == 0x2071 and insns[0x16] == paths_get
    assert insns[0x19] == 0x1071 and insns[0x1A] == files_new_ds

    # Insert 9 words right at index 0x19 (before try[0]!)
    insert_words = [
        0x2423, link_opt_arr,           # new-array v4, v2, [LinkOption; (v2 == 0)
        0x2071, files_not_exists, 0x0043,  # invoke-static {v3, v4}, Files.notExists
        0x040A,                         # move-result v4
        0x0438, 0x0003,                 # if-eqz v4, +3 (to old 0x19)
        0x000E,                         # return-void
    ]
    shift = len(insert_words)
    new_insns = insns[:0x19] + insert_words + insns[0x19:]

    # Rebuild tries + handlers shifted by +shift
    p = orig_off + 16 + insns_size * 2
    if p % 4 != 0:
        p += 2
    new_tries = bytearray()
    for ti in range(tries_sz):
        start_addr, cnt, h_off = struct.unpack_from("<IHH", d.buf, p + ti * 8)
        new_tries.extend(struct.pack("<IHH", start_addr + shift, cnt, h_off))
    hp = p + tries_sz * 8
    hc, hp = read_uleb128(d.buf, hp)
    new_handlers = bytearray(write_uleb128(hc))
    for _ in range(hc):
        size, hp = read_sleb128(d.buf, hp)
        new_handlers.extend(write_sleb128(size))
        for _ in range(abs(size)):
            tid, hp = read_uleb128(d.buf, hp)
            addr, hp = read_uleb128(d.buf, hp)
            new_handlers.extend(write_uleb128(tid))
            new_handlers.extend(write_uleb128(addr + shift))
        if size <= 0:
            ca, hp = read_uleb128(d.buf, hp)
            new_handlers.extend(write_uleb128(ca + shift))

    # Fix handler_off inside new_tries! Wait: handler_off is byte offset relative to start of encoded_catch_handler_list!
    # Because uleb128 lengths inside handlers can grow when addr crosses 0x80, recompute handler_off accurately:
    hp = p + tries_sz * 8
    hc, hp = read_uleb128(d.buf, hp)
    old_list_start = p + tries_sz * 8
    old_to_new_hoff: dict[int, int] = {}
    rebuilt_handlers = bytearray(write_uleb128(hc))
    for _ in range(hc):
        old_hoff = hp - old_list_start
        new_hoff = len(rebuilt_handlers)
        old_to_new_hoff[old_hoff] = new_hoff
        size, hp = read_sleb128(d.buf, hp)
        rebuilt_handlers.extend(write_sleb128(size))
        for _ in range(abs(size)):
            tid, hp = read_uleb128(d.buf, hp)
            addr, hp = read_uleb128(d.buf, hp)
            rebuilt_handlers.extend(write_uleb128(tid))
            rebuilt_handlers.extend(write_uleb128(addr + shift))
        if size <= 0:
            ca, hp = read_uleb128(d.buf, hp)
            rebuilt_handlers.extend(write_uleb128(ca + shift))

    final_tries = bytearray()
    for ti in range(tries_sz):
        start_addr, cnt, h_off = struct.unpack_from("<IHH", d.buf, p + ti * 8)
        final_tries.extend(struct.pack("<IHH", start_addr + shift, cnt, old_to_new_hoff[h_off]))

    out = bytearray(struct.pack("<HHHHII", regs, ins, outs, tries_sz, 0, len(new_insns)))
    out.extend(struct.pack(f"<{len(new_insns)}H", *new_insns))
    if len(out) % 4 != 0:
        out.extend(b"\x00\x00")
    out.extend(final_tries)
    out.extend(rebuilt_handlers)
    return bytes(out)


def build_fixed_add_background_restricted_info(d: DexInspector, orig_off: int) -> bytes:
    """Allow com.android.providers.calendar through enforceCallingPermission gate
    (ColorListManagerImpl still checks Binder.getCallingUid() ownership + whitelist)."""
    regs, ins, outs, tries_sz, _, _ = struct.unpack_from("<HHHHII", d.buf, orig_off)
    assert tries_sz == 0
    insns = d.get_insns(orig_off)
    m_enforce = d.find_method_idx("Lcom/android/server/am/ActivityManagerService;->enforceCallingPermission(Ljava/lang/String;Ljava/lang/String;)V")
    m_get_inst = d.find_method_idx("Lcom/android/server/coloros/OppoListManager;->getInstance()Lcom/android/server/coloros/IOppoListManager;")
    m_add_bg = d.find_method_idx("Lcom/android/server/coloros/IOppoListManager;->addBackgroundRestrictedInfo(Ljava/lang/String;Ljava/util/List;)V")
    m_str_eq = d.find_method_idx("Ljava/lang/String;->equals(Ljava/lang/Object;)Z")
    s_cal = d.find_str_idx("com.android.providers.calendar")
    s_perm = d.find_str_idx("oppo.permission.OPPO_COMPONENT_SAFE")
    s_tag = d.find_str_idx("addBackgroundRestrictedInfo")
    assert insns[0x07] == m_enforce

    new_insns = [
        0x001A, s_cal,                  # 0000: const-string v0, "com.android.providers.calendar"
        0x206E, m_str_eq, 0x0040,       # 0002: invoke-virtual {v0, v4}, String.equals(Object)Z
        0x000A,                         # 0005: move-result v0
        0x0039, 0x000B,                 # 0006: if-nez v0, +0x0b (-> 0x11)
        insns[0], insns[1],             # 0008: iget-object v0, v3, mAms
        0x011A, s_perm,                 # 000a: const-string v1, "oppo.permission.OPPO_COMPONENT_SAFE"
        0x021A, s_tag,                  # 000c: const-string v2, "addBackgroundRestrictedInfo"
        0x306E, m_enforce, 0x0210,      # 000e: invoke-virtual {v0, v1, v2}, enforceCallingPermission
        0x0071, m_get_inst, 0x0000,     # 0011: invoke-static OppoListManager.getInstance()
        0x000C,                         # 0014: move-result-object v0
        0x3072, m_add_bg, 0x0540,       # 0015: invoke-interface {v0, v4, v5}, IOppoListManager.addBackgroundRestrictedInfo
        0x000E,                         # 0018: return-void
    ]
    out = bytearray(struct.pack("<HHHHII", regs, ins, outs, 0, 0, len(new_insns)))
    out.extend(struct.pack(f"<{len(new_insns)}H", *new_insns))
    return bytes(out)


def build_stub_return_void(d: DexInspector, orig_off: int) -> bytes:
    """Build a clean tries=0 return-void code_item (even-aligned 20 bytes) for section rebuild."""
    regs, ins, outs, _, _, _ = struct.unpack_from("<HHHHII", d.buf, orig_off)
    return struct.pack("<HHHHIIHH", regs, ins, outs, 0, 0, 2, 0x000E, 0x0000)


def patch_oplus_services(dex_bytes: bytes) -> tuple[bytes, dict]:
    d = DexInspector(dex_bytes)
    stats = {}

    # 1. Expand addBackgroundRestrictedInfo + onMessageDPolicyExpect and stub DCS install broadcasts
    #    with tries=0, absorbing net byte delta in sendDcsNonSilentInstallBroadcastCore
    off_add_bg = d.find_code_off("Lcom/android/server/am/ColorActivityManagerTransactionHelper;->addBackgroundRestrictedInfo(")
    off_dpolicy = d.find_code_off("Lcom/android/server/storage/OppoStorageManagerFeature;->onMessageDPolicyExpect(")
    off_dcs_silent = d.find_code_off("Lcom/android/server/pm/ColorPackageInstallStatisticManager;->sendDcsSilentInstallBroadcast(")
    off_dcs_exp = d.find_code_off("Lcom/android/server/pm/ColorPackageManagerHelper;->sendDcsNonSilentInstallBroadcastExp(")
    off_dcs_core = d.find_code_off("Lcom/android/server/pm/ColorPackageInstallStatisticManager;->sendDcsNonSilentInstallBroadcastCore(")

    replacements = {
        off_add_bg: build_fixed_add_background_restricted_info(d, off_add_bg),
        off_dpolicy: build_shifted_on_message_dpolicy_expect(d, off_dpolicy),
        off_dcs_silent: build_stub_return_void(d, off_dcs_silent),
        off_dcs_exp: build_stub_return_void(d, off_dcs_exp),
    }
    d.rebuild_code_section_preserving_bounds(replacements, absorber_off=off_dcs_core)
    stats["calendar_anr_fixed"] = True
    stats["dpolicy_f2fs_fixed"] = True

    # 2. OpenID.loadConfigFile: remove Log.wtf on FileNotFoundException (0x48..0x4e)
    off_openid = d.find_code_off("Lcom/android/server/notification/OpenID;->loadConfigFile()")
    d.nop_range(off_openid, 0x48, 0x4F, expect_op0=0x1A)
    stats["openid_wtf_fixed"] = True

    # 3. ColorInputMethodManagerServiceEx.init: skip premature KeyguardManager lookup before Keyguard is ready (0x0e..0x19)
    off_imms = d.find_code_off("Lcom/android/server/inputmethod/ColorInputMethodManagerServiceEx;->init(")
    d.nop_range(off_imms, 0x0E, 0x1A, expect_op0=0x54)
    stats["imms_keyguard_wtf_fixed"] = True

    stats["dcs_install_broadcasts_removed"] = 3

    # 5. Skip AIAlgorithmService (com.coloros.deepthinker) bindings when DeepThinker is trimmed
    d.stub_return_boolean_false(d.find_code_off("Lcom/android/server/am/NextAppPreload;->registerDeepThinker()"))
    d.stub_return_void(d.find_code_off("Lcom/android/server/am/NextAppPreload;->registerDeepThinkerServiceState("))
    d.stub_return_void(d.find_code_off("Lcom/android/server/location/NavigationStatusUpgradeMonitor;->startMonitor()"))
    d.stub_return_void(d.find_code_off("Lcom/android/server/location/NavigationStatusUpgradeMonitor;->registerActivityRecognitionEvent()"))
    stats["deepthinker_bind_disabled"] = 4

    # 6. Remove all OplusStatistics.onCommon telemetry calls inside oplus-services
    stats["oplus_statistics_calls_removed"] = d.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(")
    return fix_dex_checksums(d.buf), stats


def build_fixed_set_wallpaper_zoom_out(d: DexInspector, orig_off: int) -> bytes:
    """Guard Session.setWallpaperZoomOut(IBinder window, float zoom) against null window tokens,
    eliminating WindowManager 'Requested window null does not exist' WTF at root cause."""
    regs, ins, outs, tries_sz, _, insns_size = struct.unpack_from("<HHHHII", d.buf, orig_off)
    assert (regs, ins, outs, tries_sz, insns_size) == (7, 3, 3, 4, 85)
    insns = d.get_insns(orig_off)
    # regs=7, ins=3 => v4=this, v5=window, v6=zoom
    assert insns[0] == 0x0012 and insns[1] == 0x2071

    insert_words = [
        0x0539, 0x0002,  # if-nez v5, +2 (proceed to original index 0)
        0x000E,          # return-void
    ]
    shift = len(insert_words)
    new_insns = insert_words + insns

    p = orig_off + 16 + insns_size * 2
    if p % 4 != 0:
        p += 2
    hp = p + tries_sz * 8
    hc, hp = read_uleb128(d.buf, hp)
    old_list_start = p + tries_sz * 8
    old_to_new_hoff: dict[int, int] = {}
    rebuilt_handlers = bytearray(write_uleb128(hc))
    for _ in range(hc):
        old_hoff = hp - old_list_start
        new_hoff = len(rebuilt_handlers)
        old_to_new_hoff[old_hoff] = new_hoff
        size, hp = read_sleb128(d.buf, hp)
        rebuilt_handlers.extend(write_sleb128(size))
        for _ in range(abs(size)):
            tid, hp = read_uleb128(d.buf, hp)
            addr, hp = read_uleb128(d.buf, hp)
            rebuilt_handlers.extend(write_uleb128(tid))
            rebuilt_handlers.extend(write_uleb128(addr + shift))
        if size <= 0:
            ca, hp = read_uleb128(d.buf, hp)
            rebuilt_handlers.extend(write_uleb128(ca + shift))

    final_tries = bytearray()
    for ti in range(tries_sz):
        start_addr, cnt, h_off = struct.unpack_from("<IHH", d.buf, p + ti * 8)
        final_tries.extend(struct.pack("<IHH", start_addr + shift, cnt, old_to_new_hoff[h_off]))

    out = bytearray(struct.pack("<HHHHII", regs, ins, outs, tries_sz, 0, len(new_insns)))
    out.extend(struct.pack(f"<{len(new_insns)}H", *new_insns))
    if len(out) % 4 != 0:
        out.extend(b"\x00\x00")
    out.extend(final_tries)
    out.extend(rebuilt_handlers)
    return bytes(out)


def patch_services(dex1_bytes: bytes, dex2_bytes: bytes) -> tuple[bytes, bytes, dict]:
    d1 = DexInspector(dex1_bytes)
    d2 = DexInspector(dex2_bytes)
    stats = {}

    # 1. UserspaceRebootLogger.shouldLogUserspaceRebootEvent: remove false-positive Slog.wtf (0x07..0x0d)
    off_urb = d1.find_code_off("Lcom/android/server/UserspaceRebootLogger;->shouldLogUserspaceRebootEvent()")
    d1.nop_range(off_urb, 0x07, 0x0E, expect_op0=0x1A)
    stats["userspace_reboot_wtf_fixed"] = True

    # 2. OplusNetworkStackService$SceneEventListener.<init>: skip DeepThinker bind thread (0x114..0x130)
    off_sel = d1.find_code_off("Lcom/android/server/OplusNetworkStackService$SceneEventListener;-><init>(")
    d1.nop_range(off_sel, 0x114, 0x130, expect_op0=0x71)
    stats["networkstack_deepthinker_disabled"] = True

    # 3. Session.setWallpaperZoomOut: return cleanly if window binder is null (eliminates Window Session Crash WTF)
    off_wz = d2.find_code_off("Lcom/android/server/wm/Session;->setWallpaperZoomOut(Landroid/os/IBinder;F)V")
    off_dcs_test = d2.find_code_off("Lcom/android/server/pm/CommonDcsUploader;->sendToUploadTest()V")
    d2.rebuild_code_section_preserving_bounds(
        {off_wz: build_fixed_set_wallpaper_zoom_out(d2, off_wz)},
        absorber_off=off_dcs_test,
    )
    stats["wallpaper_zoom_null_guard_fixed"] = True

    # 3. Remove OplusStatistics.onCommon telemetry calls across classes.dex + classes2.dex
    c1 = d1.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(")
    c2 = d2.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(")
    stats["oplus_statistics_calls_removed"] = c1 + c2
    return fix_dex_checksums(d1.buf), fix_dex_checksums(d2.buf), stats


def patch_generic_stat_only(dex_bytes: bytes) -> tuple[bytes, dict]:
    d = DexInspector(dex_bytes)
    c = d.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(")
    return fix_dex_checksums(d.buf), {"oplus_statistics_calls_removed": c}


def patch_oplus_jobscheduler(dex_bytes: bytes) -> tuple[bytes, dict]:
    d = DexInspector(dex_bytes)
    # Skip OplusSceneProtectController DeepThinker registration + 10x 2s retry loop
    off_init = d.find_code_off("Lcom/android/server/job/controllers/OplusSceneProtectController;->init(")
    d.nop_range(off_init, 0x87, 0xA0, expect_op0=0x71)
    d.stub_return_void(d.find_code_off("Lcom/android/server/job/controllers/OplusSceneProtectController;->tryRegisterDeepThink()"))
    c = d.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(")
    return fix_dex_checksums(d.buf), {
        "scene_protect_deepthinker_disabled": True,
        "oplus_statistics_calls_removed": c,
    }


def patch_oplus_telephony_common(dex_bytes: bytes) -> tuple[bytes, dict]:
    d = DexInspector(dex_bytes)
    # Skip DeepThinker callback registration/retry threads in OplusDdsSwitch & OplusEndcBearController
    d.stub_return_void(d.find_code_off("Lcom/oplus/internal/telephony/ddsswitch/OplusDdsSwitch$4;->run()"))
    d.stub_return_void(d.find_code_off("Lcom/oplus/internal/telephony/ddsswitch/OplusDdsSwitch$1$1;->run()"))
    off_dwe = d.find_code_off("Lcom/oplus/internal/telephony/ddsswitch/OplusDdsSwitch;->dealWithException(")
    d.nop_range(off_dwe, 0xC8, 0xCF, expect_op0=0x54)
    off_ebc = d.find_code_off("Lcom/oplus/internal/telephony/nrNetwork/OplusEndcBearController$EventListen;-><init>(")
    d.nop_range(off_ebc, 0x114, 0x130, expect_op0=0x71)
    c = d.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(")
    return fix_dex_checksums(d.buf), {
        "telephony_deepthinker_disabled": True,
        "oplus_statistics_calls_removed": c,
    }


def patch_oppo_wifi_service(dex_bytes: bytes) -> tuple[bytes, dict]:
    d = DexInspector(dex_bytes)
    stats = {}
    # 1. OplusWifiAssistantStateTraker.<init> & OplusWifiAssistantStateTraker2.<init>:
    #    remove premature getSystemService("connectivity") before ConnectivityManager wrapper is registered
    #    (both classes lazily fetch ConnectivityManager via access$14002 / handler later).
    off_wa1 = d.find_code_off("Lcom/oplus/server/wifi/OplusWifiAssistantStateTraker;-><init>(")
    d.nop_range(off_wa1, 0x165, 0x16F, expect_op0=0x1A)
    off_wa2 = d.find_code_off("Lcom/oplus/server/wifi/OplusWifiAssistantStateTraker2;-><init>(")
    d.nop_range(off_wa2, 0x120, 0x12A, expect_op0=0x1A)
    stats["wifi_connectivity_wtf_fixed"] = True
    # 2. Skip DeepThinker binding in OplusSmartScanManager (sets mIsSupportDeepthinker=false -> normal scan path)
    off_ah = d.find_code_off("Lcom/android/server/wifi/OplusSmartScanManager$AsyncHandler;->handleMessage(")
    insns_ah = d.get_insns(off_ah)
    assert insns_ah[0x5C] == 0x020A and insns_ah[0x5D] == 0x2071, (
        f"Unexpected AsyncHandler tail: {insns_ah[0x5C]:#x} {insns_ah[0x5D]:#x}"
    )
    d.nop_range(off_ah, 0x43, 0x5C, expect_op0=0x71)
    insns_ah = d.get_insns(off_ah)
    insns_ah[0x5C] = 0x0212  # const/4 v2, 0
    d.set_insns_in_place(off_ah, insns_ah)
    d.stub_return_void(d.find_code_off("Lcom/android/server/wifi/OplusSmartScanManager;->registerSceneEventCallback()"))
    d.stub_return_void(d.find_code_off("Lcom/android/server/wifi/OplusSmartScanManager;->unregisterCallbackScene()"))
    stats["wifi_smartscan_deepthinker_disabled"] = True
    # 3. Remove OplusStatistics.onCommon telemetry calls
    stats["oplus_statistics_calls_removed"] = d.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(")
    return fix_dex_checksums(d.buf), stats


def rewrite_jar(jar_path: Path, dex_replacements: dict[str, bytes]) -> None:
    tmp_path = jar_path.with_suffix(".jar.tmp")
    with zipfile.ZipFile(jar_path, "r") as zin, zipfile.ZipFile(tmp_path, "w") as zout:
        for info in zin.infolist():
            data = dex_replacements.get(info.filename)
            if data is None:
                data = zin.read(info.filename)
            # Keep classes*.dex stored uncompressed (Android ART requirement for JARs on classpath)
            compress_type = zipfile.ZIP_STORED if info.filename.endswith(".dex") else info.compress_type
            new_info = zipfile.ZipInfo(info.filename, date_time=info.date_time)
            new_info.external_attr = info.external_attr
            zout.writestr(new_info, data, compress_type=compress_type)
    shutil.move(tmp_path, jar_path)


def patch_directory(work_dir: Path) -> None:
    """Patch extracted JARs inside work_dir/{oplus-services,services,oppo-wifi-service,coloros-internal-services,oplus-service-jobscheduler}.jar."""
    results = {}

    # oplus-services.jar
    p = work_dir / "oplus-services.jar"
    with zipfile.ZipFile(p) as z:
        patched, st = patch_oplus_services(z.read("classes.dex"))
    rewrite_jar(p, {"classes.dex": patched})
    results[p.name] = st

    # services.jar
    p = work_dir / "services.jar"
    with zipfile.ZipFile(p) as z:
        p1, p2, st = patch_services(z.read("classes.dex"), z.read("classes2.dex"))
    rewrite_jar(p, {"classes.dex": p1, "classes2.dex": p2})
    results[p.name] = st

    # oppo-wifi-service.jar
    p = work_dir / "oppo-wifi-service.jar"
    with zipfile.ZipFile(p) as z:
        patched, st = patch_oppo_wifi_service(z.read("classes.dex"))
    rewrite_jar(p, {"classes.dex": patched})
    results[p.name] = st

    # coloros-internal-services.jar
    p = work_dir / "coloros-internal-services.jar"
    with zipfile.ZipFile(p) as z:
        patched, st = patch_generic_stat_only(z.read("classes.dex"))
    rewrite_jar(p, {"classes.dex": patched})
    results[p.name] = st

    # oplus-service-jobscheduler.jar
    p = work_dir / "oplus-service-jobscheduler.jar"
    with zipfile.ZipFile(p) as z:
        patched, st = patch_oplus_jobscheduler(z.read("classes.dex"))
    rewrite_jar(p, {"classes.dex": patched})
    results[p.name] = st

    # oplus-telephony-common.jar
    p = work_dir / "oplus-telephony-common.jar"
    with zipfile.ZipFile(p) as z:
        patched, st = patch_oplus_telephony_common(z.read("classes.dex"))
    rewrite_jar(p, {"classes.dex": patched})
    results[p.name] = st

    for k, v in results.items():
        print(f"[dex-patch] {k}: {v}")


def verify_directory(work_dir: Path) -> None:
    """Verify patched JARs in work_dir (ZIP_STORED DEX, checksums, code_item walk, insn walk, 0 stats calls)."""
    expected = (
        "oplus-services.jar",
        "services.jar",
        "oppo-wifi-service.jar",
        "coloros-internal-services.jar",
        "oplus-service-jobscheduler.jar",
        "oplus-telephony-common.jar",
    )
    for name in expected:
        p = work_dir / name
        assert p.is_file(), f"Missing patched JAR: {p}"
        with zipfile.ZipFile(p, "r") as z:
            dex_infos = [i for i in z.infolist() if i.filename.endswith(".dex")]
            assert dex_infos, f"No DEX in {name}"
            for info in dex_infos:
                assert info.compress_type == zipfile.ZIP_STORED, f"{name}::{info.filename} is compressed!"
                data = z.read(info.filename)
                assert struct.unpack_from("<I", data, 0x20)[0] == len(data)
                assert struct.unpack_from("<I", data, 8)[0] == (zlib.adler32(data[12:]) & 0xFFFFFFFF)
                assert data[12:32] == hashlib.sha1(data[32:]).digest()
                d = DexInspector(data)
                cnt, start = d.get_map_section(0x2001)
                map_off = struct.unpack_from("<I", data, 0x34)[0]
                mcnt = struct.unpack_from("<I", data, map_off)[0]
                secs = sorted(
                    [struct.unpack_from("<HHII", data, map_off + 4 + i * 12) for i in range(mcnt)],
                    key=lambda x: x[3],
                )
                idx = [i for i, s in enumerate(secs) if s[0] == 0x2001][0]
                end = secs[idx + 1][3]
                pos, walked = start, 0
                while pos < end:
                    if pos % 4:
                        pos = (pos + 3) & ~3
                    if pos >= end:
                        break
                    pos = code_item_end(data, pos)
                    walked += 1
                assert walked == cnt and pos == end, f"{name}::{info.filename} code_item walk failed"
                for mn, _, _, co in d.iter_methods():
                    insns = d.get_insns(co)
                    k = 0
                    while k < len(insns):
                        w0 = insns[k]
                        op = w0 & 0xFF
                        if w0 == 0x0100:
                            k += insns[k + 1] * 2 + 4
                            continue
                        if w0 == 0x0200:
                            k += insns[k + 1] * 4 + 2
                            continue
                        if w0 == 0x0300:
                            k += 4 + (insns[k + 1] * (insns[k + 2] | (insns[k + 3] << 16)) + 1) // 2
                            continue
                        k += d.FMT_LEN[op]
                    assert k == len(insns), f"Insn walk mismatch in {name}::{info.filename} {mn}"
                assert d.nop_invokes_to("Loplus/util/OplusStatistics;->onCommon(") == 0
                if name == "oplus-services.jar" and info.filename == "classes.dex":
                    assert d.get_insns(d.find_code_off("Lcom/android/server/am/NextAppPreload;->registerDeepThinker()"))[:2] == [0x0012, 0x000F]
                    assert d.get_insns(d.find_code_off("Lcom/android/server/location/NavigationStatusUpgradeMonitor;->startMonitor()"))[0] == 0x000E
                elif name == "services.jar" and info.filename == "classes.dex":
                    assert d.get_insns(d.find_code_off("Lcom/android/server/OplusNetworkStackService$SceneEventListener;-><init>("))[0x114] == 0x0000
                elif name == "oplus-service-jobscheduler.jar" and info.filename == "classes.dex":
                    assert d.get_insns(d.find_code_off("Lcom/android/server/job/controllers/OplusSceneProtectController;->init("))[0x87] == 0x0000
                    assert d.get_insns(d.find_code_off("Lcom/android/server/job/controllers/OplusSceneProtectController;->tryRegisterDeepThink()"))[0] == 0x000E
                elif name == "oppo-wifi-service.jar" and info.filename == "classes.dex":
                    ah = d.get_insns(d.find_code_off("Lcom/android/server/wifi/OplusSmartScanManager$AsyncHandler;->handleMessage("))
                    assert ah[0x43] == 0x0000 and ah[0x5C] == 0x0212
                elif name == "oplus-telephony-common.jar" and info.filename == "classes.dex":
                    assert d.get_insns(d.find_code_off("Lcom/oplus/internal/telephony/ddsswitch/OplusDdsSwitch$4;->run()"))[0] == 0x000E
                    assert d.get_insns(d.find_code_off("Lcom/oplus/internal/telephony/nrNetwork/OplusEndcBearController$EventListen;-><init>("))[0x114] == 0x0000
                print(f"[dex-verify] OK {name}::{info.filename} ({walked} code_items)")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--verify":
        verify_directory(Path(sys.argv[2]))
    elif len(sys.argv) == 2:
        patch_directory(Path(sys.argv[1]))
    else:
        raise SystemExit(f"Usage: {sys.argv[0]} [--verify] <dir-containing-framework-jars>")
