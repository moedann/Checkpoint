package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class GateQuestionSelectorTest {
    private fun legacy(id: String, enabled: Boolean = true) = ReviewQuestionModel(id, "book", "q-$id", "a-$id", 0L, 0L, enabled)

    @Test fun questionsSharingAPassageBecomeOneUnitAtTheirFirstPosition() {
        val units = PackUnits.group("p", listOf("q1" to null, "q2" to "P1", "q3" to null, "q4" to "P1", "q5" to "P2"))
        assertEquals(listOf(listOf("q1"), listOf("q2", "q4"), listOf("q3"), listOf("q5")), units.map { it.questionIds })
        assertTrue(units.all { it.packId == "p" })
    }

    @Test fun selectsCountUnitsFromLegacyAndPackPools() {
        val selector = GateQuestionSelector { it } // 並べ替えなし
        val packUnits = listOf(PackUnitRef("p", listOf("a")), PackUnitRef("p", listOf("b", "c")))
        val selected = selector.select(listOf(legacy("x"), legacy("off", enabled = false)), packUnits, 2)
        assertEquals(listOf<GateItem>(GateItem.Legacy(legacy("x")), GateItem.Pack(packUnits[0])), selected)
    }

    @Test fun aPassageUnitCountsAsOneEvenWithSeveralQuestions() {
        val selector = GateQuestionSelector { it }
        val selected = selector.select(emptyList(), listOf(PackUnitRef("p", listOf("a", "b", "c"))), 1)
        assertEquals(1, selected.size)
        assertEquals(listOf("a", "b", "c"), (selected.single() as GateItem.Pack).unit.questionIds)
    }

    @Test fun emptyPoolsOrZeroCountSelectNothingWithoutBlocking() {
        val selector = GateQuestionSelector()
        assertEquals(emptyList<GateItem>(), selector.select(emptyList(), emptyList(), 3))
        assertEquals(emptyList<GateItem>(), selector.select(listOf(legacy("x")), emptyList(), 0))
    }

    @Test fun defaultSelectionCanReturnEveryItem() {
        val selector = GateQuestionSelector()
        val seen = hashSetOf<String>()
        repeat(200) {
            when (val item = selector.select(listOf(legacy("x")), listOf(PackUnitRef("p", listOf("a"))), 1).single()) {
                is GateItem.Legacy -> seen += item.question.id
                is GateItem.Pack -> seen += item.unit.questionIds.single()
                is GateItem.Generated -> Unit
            }
        }
        assertEquals(setOf("x", "a"), seen)
    }
}
