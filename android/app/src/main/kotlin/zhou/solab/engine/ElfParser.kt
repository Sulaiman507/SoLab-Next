package zhou.solab.engine

import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.charset.CodingErrorAction
import kotlin.math.min

class ElfParser(private val data: ByteArray) {
    fun parse(): ElfFile {
        require(data.size >= 16 && data[0] == 0x7f.toByte() && data[1] == 'E'.code.toByte() && data[2] == 'L'.code.toByte() && data[3] == 'F'.code.toByte()) {
            "Not an ELF file"
        }
        val bits = if (data[4].toInt() == 2) 64 else 32
        val little = data[5].toInt() != 2
        val r = Reader(data, little)
        val type = r.u16(16)
        val machine = r.u16(18)
        val entry = if (bits == 64) r.u64(24) else r.u32(24)
        val shoff = if (bits == 64) r.u64(40) else r.u32(32)
        val shentsize = if (bits == 64) r.u16(58) else r.u16(46)
        var shnum = if (bits == 64) r.u16(60) else r.u16(48)
        var shstrndx = if (bits == 64) r.u16(62) else r.u16(50)
        // m-60: extended section numbering. shnum==0 with a section
        // table means the real count is section[0].sh_size; shstrndx
        // 0xFFFF (SHN_XINDEX) means section[0].sh_link.
        val sectionHeaderSize = if (bits == 64) 64 else 40
        fun sectionZeroField(sizeField: Boolean): Long {
            if (shoff <= 0L || shoff > data.size.toLong() - sectionHeaderSize) return 0L
            val base = shoff.toInt()
            return if (bits == 64) {
                if (sizeField) r.u64(base + 32) else r.u32(base + 40)
            } else {
                if (sizeField) r.u32(base + 20) else r.u32(base + 24)
            }
        }
        if (shnum == 0 && shoff > 0L) {
            shnum = sectionZeroField(sizeField = true).coerceIn(0L, MAX_SECTIONS.toLong()).toInt()
        }
        if (shstrndx == 0xFFFF) {
            shstrndx = sectionZeroField(sizeField = false).coerceIn(0L, Int.MAX_VALUE.toLong()).toInt()
        }
        shnum = shnum.coerceAtMost(MAX_SECTIONS)

        val rawSections = (0 until shnum).mapNotNull { idx ->
            val offLong = shoff + idx.toLong() * shentsize
            // m-60: Long bounds; a truncated table ends the list
            // instead of throwing or aliasing into range.
            if (shentsize < sectionHeaderSize || offLong < 0L ||
                offLong > data.size.toLong() - sectionHeaderSize
            ) {
                return@mapNotNull null
            }
            val off = offLong.toInt()
            RawSection(
                nameOffset = r.u32(off).toInt(),
                type = r.u32(off + 4),
                flags = if (bits == 64) r.u64(off + 8) else r.u32(off + 8),
                addr = if (bits == 64) r.u64(off + 16) else r.u32(off + 12),
                offset = if (bits == 64) r.u64(off + 24) else r.u32(off + 16),
                size = if (bits == 64) r.u64(off + 32) else r.u32(off + 20),
                link = if (bits == 64) r.u32(off + 40).toInt() else r.u32(off + 24).toInt(),
                info = if (bits == 64) r.u32(off + 44).toInt() else r.u32(off + 28).toInt(),
                addralign = if (bits == 64) r.u64(off + 48) else r.u32(off + 32),
                entsize = if (bits == 64) r.u64(off + 56) else r.u32(off + 36),
            )
        }
        val shstr = rawSections.getOrNull(shstrndx)?.bytes(data) ?: ByteArray(0)
        val sections = rawSections.map {
            SectionInfo(
                name = cstr(shstr, it.nameOffset),
                type = it.type,
                flags = it.flags,
                addr = it.addr,
                offset = it.offset,
                size = it.size,
                link = it.link,
                info = it.info,
                addralign = it.addralign,
                entsize = it.entsize,
            )
        }
        val symbols = mutableListOf<SymbolInfo>()
        val dynSymbols = mutableListOf<SymbolInfo>()
        for ((index, sec) in sections.withIndex()) {
            if (sec.type != 2L && sec.type != 11L) continue
            val strtab = sections.getOrNull(sec.link)?.let { sectionBytes(it) } ?: ByteArray(0)
            val count = boundedEntryCount(sec, if (bits == 64) 24 else 16)
            val dest = if (sec.type == 11L) dynSymbols else symbols
            for (i in 0 until count) {
                val offLong = sec.offset + i.toLong() * sec.entsize
                if (offLong < 0L || offLong > data.size.toLong() - (if (bits == 64) 24 else 16)) continue
                val off = offLong.toInt()
                val nameOffset: Int
                val info: Int
                val other: Int
                val shndx: Int
                val value: Long
                val size: Long
                if (bits == 64) {
                    nameOffset = r.u32(off).toInt()
                    info = r.u8(off + 4)
                    other = r.u8(off + 5)
                    shndx = r.u16(off + 6)
                    value = r.u64(off + 8)
                    size = r.u64(off + 16)
                } else {
                    nameOffset = r.u32(off).toInt()
                    value = r.u32(off + 4)
                    size = r.u32(off + 8)
                    info = r.u8(off + 12)
                    other = r.u8(off + 13)
                    shndx = r.u16(off + 14)
                }
                val name = cstr(strtab, nameOffset)
                if (name.isEmpty()) continue
                val bind = when (info ushr 4) { 0 -> "LOCAL"; 1 -> "GLOBAL"; 2 -> "WEAK"; else -> "OTHER" }
                val typ = when (info and 0xf) { 0 -> "NOTYPE"; 1 -> "OBJECT"; 2 -> "FUNC"; 6 -> "TLS"; else -> "OTHER" }
                val vis = when (other and 0x3) { 0 -> "DEFAULT"; 1 -> "INTERNAL"; 2 -> "HIDDEN"; 3 -> "PROTECTED"; else -> "DEFAULT" }
                dest += SymbolInfo(name, bind, typ, vis, shndx, value, size, shndx == 0, bind != "LOCAL" && shndx != 0)
            }
        }
        val allSymbols = symbols + dynSymbols
        val relocs = mutableListOf<RelocInfo>()
        for (sec in sections) {
            if (sec.type != 9L && sec.type != 4L) continue
            val symtab = if (sec.link in sections.indices) {
                val linked = sections[sec.link]
                if (linked.type == 11L) dynSymbols else symbols
            } else allSymbols
            val relocEntrySize = when {
                bits == 64 && sec.type == 4L -> 24
                bits == 64 -> 16
                sec.type == 4L -> 12
                else -> 8
            }
            val count = boundedEntryCount(sec, relocEntrySize)
            for (i in 0 until count) {
                val offLong = sec.offset + i.toLong() * sec.entsize
                // m-60: reloc loop gets the same bounds check as symbols.
                if (offLong < 0L || offLong > data.size.toLong() - relocEntrySize) continue
                val off = offLong.toInt()
                val relocOffset: Long
                val info: Long
                val addend: Long
                if (bits == 64) {
                    relocOffset = r.u64(off)
                    info = r.u64(off + 8)
                    addend = if (sec.type == 4L) r.s64(off + 16) else 0L
                } else {
                    relocOffset = r.u32(off)
                    info = r.u32(off + 4)
                    addend = if (sec.type == 4L) r.s32(off + 8).toLong() else 0L
                }
                val symIndex = if (bits == 64) (info ushr 32).toInt() else (info ushr 8).toInt()
                val relocType = if (bits == 64) info and 0xffffffffL else info and 0xff
                relocs += RelocInfo(sec.name, relocOffset, relocType, symtab.getOrNull(symIndex)?.name.orEmpty(), addend)
            }
        }
        val strings = mutableListOf<StringInfo>()
        for (sec in sections) {
            if (sec.name !in setOf(".rodata", ".strtab", ".dynstr", ".data.rel.ro", ".data")) continue
            extractStrings(sectionBytes(sec), sec.offset, sec.name, strings)
        }
        return ElfFile(data, bits, little, type, machine, entry, sections, symbols, dynSymbols, relocs, strings)
    }

    private fun sectionBytes(section: SectionInfo): ByteArray {
        if (section.offset < 0L || section.size <= 0L || section.offset >= data.size.toLong()) {
            return ByteArray(0)
        }
        val start = section.offset.toInt()
        val end = min(data.size.toLong(), section.offset + section.size).toInt()
        return if (end > start) data.copyOfRange(start, end) else ByteArray(0)
    }

    // m-60: entry count bounded by both the section size and the
    // bytes actually present, with an absolute cap so a crafted
    // size/entsize cannot burn unbounded CPU.
    private fun boundedEntryCount(sec: SectionInfo, minEntrySize: Int): Int {
        if (sec.entsize < minEntrySize.toLong() || sec.size <= 0L) return 0
        if (sec.offset < 0L || sec.offset >= data.size.toLong()) return 0
        val present = data.size.toLong() - sec.offset
        val bySection = sec.size / sec.entsize
        val byPresent = present / sec.entsize
        return minOf(bySection, byPresent, MAX_TABLE_ENTRIES.toLong()).toInt()
    }

    private fun extractStrings(bytes: ByteArray, base: Long, section: String, out: MutableList<StringInfo>) {
        var start = 0
        var i = 0
        while (i <= bytes.size) {
            if (i == bytes.size || bytes[i] == 0.toByte()) {
                emitStringCandidate(bytes, start, i, base, section, out)
                start = i + 1
            }
            i++
        }
    }

    private fun emitStringCandidate(bytes: ByteArray, start: Int, end: Int, base: Long, section: String, out: MutableList<StringInfo>) {
        if (end - start < 4) return
        val raw = bytes.copyOfRange(start, end)
        val text = runCatching {
            Charsets.UTF_8.newDecoder()
                .onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT)
                .decode(ByteBuffer.wrap(raw))
                .toString()
        }.getOrNull() ?: return
        val clean = text.takeWhile { it == '\t' || it == '\n' || it == '\r' || !it.isISOControl() }.trimEnd()
        if (clean.length < 2) return
        val useful = clean.any { it.isLetterOrDigit() || Character.UnicodeScript.of(it.code) == Character.UnicodeScript.HAN }
        val mostlyText = clean.count { it == '\t' || it == '\n' || it == '\r' || !it.isISOControl() } >= clean.length
        if (useful && mostlyText) {
            out += StringInfo(base + start, clean.take(1024), raw.size, section)
        }
    }

    private fun cstr(bytes: ByteArray, offset: Int): String {
        if (offset < 0 || offset >= bytes.size) return ""
        var end = offset
        while (end < bytes.size && bytes[end] != 0.toByte()) end++
        return bytes.copyOfRange(offset, end).toString(Charsets.UTF_8)
    }

    private data class RawSection(
        val nameOffset: Int,
        val type: Long,
        val flags: Long,
        val addr: Long,
        val offset: Long,
        val size: Long,
        val link: Int,
        val info: Int,
        val addralign: Long,
        val entsize: Long,
    ) {
        fun bytes(data: ByteArray): ByteArray {
            if (offset < 0L || size <= 0L || offset >= data.size.toLong()) return ByteArray(0)
            val start = offset.toInt()
            val end = min(data.size.toLong(), offset + size).toInt()
            return if (end > start) data.copyOfRange(start, end) else ByteArray(0)
        }
    }

    private class Reader(private val bytes: ByteArray, little: Boolean) {
        private val order = if (little) ByteOrder.LITTLE_ENDIAN else ByteOrder.BIG_ENDIAN
        // m-60: bounds-checked reads; corrupt offsets read as 0
        // instead of throwing IndexOutOfBounds out of parse().
        private fun inRange(o: Int, width: Int): Boolean =
            o >= 0 && o.toLong() + width.toLong() <= bytes.size.toLong()
        fun u8(o: Int): Int = if (inRange(o, 1)) bytes[o].toInt() and 0xff else 0
        fun u16(o: Int): Int = if (inRange(o, 2)) ByteBuffer.wrap(bytes, o, 2).order(order).short.toInt() and 0xffff else 0
        fun u32(o: Int): Long = if (inRange(o, 4)) ByteBuffer.wrap(bytes, o, 4).order(order).int.toLong() and 0xffffffffL else 0L
        fun s32(o: Int): Int = if (inRange(o, 4)) ByteBuffer.wrap(bytes, o, 4).order(order).int else 0
        fun u64(o: Int): Long = if (inRange(o, 8)) ByteBuffer.wrap(bytes, o, 8).order(order).long else 0L
        fun s64(o: Int): Long = if (inRange(o, 8)) ByteBuffer.wrap(bytes, o, 8).order(order).long else 0L
    }

    private companion object {
        const val MAX_SECTIONS = 4096
        const val MAX_TABLE_ENTRIES = 2_000_000
    }
}
