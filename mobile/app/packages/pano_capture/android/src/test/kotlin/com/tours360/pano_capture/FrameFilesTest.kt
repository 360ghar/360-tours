package com.tours360.pano_capture

import java.io.File
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class FrameFilesTest {
    @get:Rule val temp = TemporaryFolder()

    @Test fun failedPreviewCleansOnlyNewOutputs() {
        val frame = File(temp.root, "full.jpg")
        val preview = File(temp.root, "small.jpg")
        assertThrows(OutOfMemoryError::class.java) {
            writeFrameFiles(frame, preview) {
                frame.writeText("full")
                preview.writeText("partial")
                throw OutOfMemoryError("resize")
            }
        }
        assertFalse(frame.exists())
        assertFalse(preview.exists())
        preview.writeText("previous")
        assertThrows(IllegalStateException::class.java) {
            writeFrameFiles(frame, preview) { error("unexpected") }
        }
        assertFalse(frame.exists())
        assertEquals("previous", preview.readText())
        writeFrameFiles(frame, null) { frame.writeText("complete") }
        assertEquals("complete", frame.readText())
    }
}
