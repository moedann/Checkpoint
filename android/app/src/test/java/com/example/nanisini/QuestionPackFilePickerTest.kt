package com.example.nanisini

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertNull
import org.junit.Test

class QuestionPackFilePickerTest {
    @Test fun readsUpToTheLimit() {
        val data = ByteArray(20_000) { (it % 251).toByte() }
        assertArrayEquals(data, QuestionPackFilePicker.readBounded(data.inputStream(), 20_000))
    }

    @Test fun stopsWhenOverTheLimit() {
        assertNull(QuestionPackFilePicker.readBounded(ByteArray(20_001).inputStream(), 20_000))
    }
}
