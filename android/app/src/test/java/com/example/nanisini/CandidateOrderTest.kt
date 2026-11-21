package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Test

class CandidateOrderTest {
    @Test fun noOrderKeepsOriginal() {
        assertEquals(listOf("a", "b", "c"), CandidateOrder.apply(listOf("a", "b", "c"), emptyList()) { it })
    }

    @Test fun savedOrderFirstThenNewOnesInOriginalOrder() {
        assertEquals(listOf("c", "a", "b", "d"), CandidateOrder.apply(listOf("a", "b", "c", "d"), listOf("c", "a")) { it })
    }

    @Test fun deletedIdsInOrderAreIgnored() {
        assertEquals(listOf("b", "a"), CandidateOrder.apply(listOf("a", "b"), listOf("x", "b", "a")) { it })
    }
}
