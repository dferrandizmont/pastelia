package es.pastelia.app.rotation

import org.junit.Test

class RotationQueuePolicyTest {
    private val favorite = QueueEntry("a.png", "favorite A", "", null)
    private val variant = QueueEntry("variant.png", "variant of A", "", null)
    private val surprise = QueueEntry("surprise.png", "surprise", "", null)
    private val newFavorite = QueueEntry("b.png", "favorite B", "", null)
    private val saved = SavedFrame(0, 0, favorite.file, null, 0, favorite.recipe)
    private val initial = QueueManifest(listOf(favorite, variant), revision = 0)
    private val pruned = QueueManifest(revision = 1, lastFavoriteRemoval = true)

    @Test
    fun replacesAFrameAlreadyOnScreen() {
        check(initial.savedFrameStatus(saved) == SavedFrameStatus.CURRENT)
        check(pruned.savedFrameStatus(saved) == SavedFrameStatus.AWAITING_REPLACEMENT)
        val filled = pruned.copy(entries = listOf(surprise))
        check(filled.savedFrameStatus(saved) == SavedFrameStatus.REPLACEMENT_READY)
        val replacement = saved.copy(file = surprise.file, recipe = surprise.recipe, queueRevision = 1)
        check(filled.savedFrameStatus(replacement) == SavedFrameStatus.CURRENT)
    }

    @Test
    fun replacesWhenThePruneAndRefillArriveTogether() {
        check(initial.savedFrameStatus(saved) == SavedFrameStatus.CURRENT)
        val filled = pruned.copy(entries = listOf(newFavorite))
        check(filled.savedFrameStatus(saved) == SavedFrameStatus.REPLACEMENT_READY)
    }

    @Test
    fun dropsInvalidatedFramesDuringTheFade() {
        val incoming = saved.copy(slot = 1, position = 1, file = variant.file, recipe = variant.recipe)
        check(!initial.invalidates(saved))
        check(!initial.invalidates(incoming))
        val previousRemoved = QueueManifest(listOf(variant), revision = 1)
        check(previousRemoved.invalidates(saved))
        check(!previousRemoved.invalidates(incoming))
        check(pruned.invalidates(incoming))
        check(pruned.copy(entries = listOf(surprise)).invalidates(incoming))
    }

    @Test
    fun keepsTheCurrentFrameAcrossAnOrdinaryRefill() {
        val refill = QueueManifest(listOf(surprise), revision = 0)
        check(!refill.invalidates(saved))
        check(refill.savedFrameStatus(saved) == SavedFrameStatus.CURRENT)
        val ordinaryPrune = QueueManifest(listOf(surprise), revision = 1)
        check(ordinaryPrune.savedFrameStatus(saved) == SavedFrameStatus.INVALIDATED)
    }
}
