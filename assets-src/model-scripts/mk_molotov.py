import sys; import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ps1_items import *
def molotov(c):
    # liquor bottle with a burning rag stuffed in the neck
    loft('item', 'r0', c, [(.0, .05, .05, 0, 0), (.16, .05, .05, 0, 0), (.2, .035, .035, 0, 0), (.24, .018, .018, 0, 0), (.3, .018, .018, 0, 0)], sides=8)
    loft('item', 'r1', c, [(.29, .022, .022, 0, 0), (.33, .03, .025, .01, 0), (.37, .012, .02, .02, .01)], sides=5)
    c.fill('r0', 0x6a4a1c, noise=0.08); c.rect('r0', .25, .55, .2, .55, 0xd8c8a0); c.rect('r0', .3, .5, .3, .45, 0x8a2a1a)
    c.rect('r0', 0, .08, 0, 1, 0x9a7a40); c.shade('r0', 1.15, .7, .8)
    c.fill('r1', 0xd8c8a8, noise=0.15); c.rect('r1', 0, 1, .6, 1, 0xff8020)
pk('item_molotov', molotov)
