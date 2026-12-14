package es.pastelia.app.rotation

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class RecentRotationRecipesTest {
    @get:Rule val folder = TemporaryFolder()

    @Test
    fun keepsOnlyTheSixMostRecentlyPresentedRecipes() {
        val presented = (1..8).map { RecentRotationRecipe("recipe-$it", "file-$it.png") }
        val recent = presented.fold(emptyList<RecentRotationRecipe>()) { list, frame ->
            list.withPresented(frame)
        }

        assertEquals(presented.takeLast(6).reversed(), recent)
    }

    @Test
    fun collapsesConsecutiveRecipesAndKeepsTheLatestFile() {
        val before = RecentRotationRecipe("A", "first.png")
        val current = RecentRotationRecipe("A", "current.png")
        val other = RecentRotationRecipe("B", null)

        assertEquals(listOf(current, other, before), listOf(before, other, before).withPresented(current))
        assertEquals(listOf(other, current), listOf(current).withPresented(other))
    }

    @Test
    fun recordsTheSameDailyWallpaperAfterDisableAndReenableWithoutSeeingNever() {
        val mode = folder.newFile("rotation-mode").apply { writeText("daily") }
        val directory = folder.newFolder("recent")
        val recipes = File(directory, "recipes.json")
        val recording = RecentFrameRecording(recipes)
        var writes = 0
        fun present(onlyIfNeeded: Boolean) = recording.record(onlyIfNeeded) {
            if (mode.readText() == "never") return@record false
            recipes.writeText("same recipe")
            writes++
            true
        }

        present(onlyIfNeeded = false)
        present(onlyIfNeeded = true)
        assertEquals(1, writes)

        mode.writeText("never")
        assertTrue(directory.renameTo(File(folder.root, "detached")))
        assertFalse(recipes.exists())
        assertTrue(directory.mkdir())
        mode.writeText("daily")

        present(onlyIfNeeded = true)
        assertEquals("same recipe", recipes.readText())
        present(onlyIfNeeded = true)
        assertEquals(2, writes)
    }
}
