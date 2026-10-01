class_name StoreOffer
extends Resource
## One thing the quartermaster sells, and what it costs in gold.

## What is sold. A fresh one is made for every sale.
@export var definition: ItemDefinition

## What it costs, in gold.
@export_range(1, 100000, 1) var price: int = 10
