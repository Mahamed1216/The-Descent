class_name WallSconce
extends Torch
## A torch bracketed to a wall.
##
## Mechanically a [Torch] with a smaller reach, so everything Phase 2 built
## applies unchanged: it occludes, it flickers, it can be put out, and a creature
## can see you standing in it.
##
## It exists separately because it reads differently and is placed differently. A
## brazier stands in a room and lights it; a sconce marks a wall and a route. A
## corridor has no floor space for a brazier and is exactly where a player
## without a torch is most lost, so corridors carry these instead.
##
## Unlike the plain torch it has a body to look at: its scene sets the sconce
## fixture, and [Torch] draws it, with its flame only while it burns. A light with
## nothing to look at gives a player no way to tell a lit corridor from a lucky
## one, and no way to remember which corridor they have already walked down.
