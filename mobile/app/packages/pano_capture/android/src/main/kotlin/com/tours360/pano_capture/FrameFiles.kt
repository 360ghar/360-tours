package com.tours360.pano_capture

import java.io.File

/** Claim each output exclusively. A failed decode, EXIF update or preview
 * compression must not leak files, or remove an earlier frame on collision. */
internal fun <T> writeFrameFiles(frame: File, preview: File?, write: () -> T): T {
    check(frame.createNewFile())
    var claimedPreview = false
    var complete = false
    try {
        if (preview != null) {
            check(preview.createNewFile())
            claimedPreview = true
        }
        val result = write()
        complete = true
        return result
    } finally {
        if (!complete) {
            if (claimedPreview) preview?.delete()
            frame.delete()
        }
    }
}
