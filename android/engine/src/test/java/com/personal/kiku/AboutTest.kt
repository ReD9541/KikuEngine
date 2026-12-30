package com.personal.kiku

import org.junit.Assert.assertEquals
import org.junit.Test

class AboutTest {
    @Test fun leftoversOfPronunciationsGo() {
        assertEquals("Shawn Peter Raul Mendes (born August 8, 1998) sings.", About("Shawn Peter Raul Mendes (; born August 8, 1998) sings." + About.MARK).words)
        assertEquals("The song turned into a hit (in 1958).", About("The song () turned into a hit (in 1958).").words)
    }
}
