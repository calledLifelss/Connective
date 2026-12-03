package com.connective.app

import connective.libbox.StringIterator

/** gomobile StringIterator adapter (same shape as the upstream
 * client's StringArray): libbox pulls via hasNext/next. */
class BoxStringArray(private val items: Iterator<String>) : StringIterator {
    constructor(items: Iterable<String>) : this(items.iterator())

    override fun len(): Int = 0 // unused by the core

    override fun hasNext(): Boolean = items.hasNext()

    override fun next(): String = items.next()
}
