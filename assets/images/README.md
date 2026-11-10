# Card Artwork

## Shopping Categories

The nine shopping-category images were supplied by the user as 2048 x 2048 JPEG
files in `الاقسام.zip` and converted on 2026-11-10. The local ZIP is preserved at
the repository root, outside the bundled `assets/images/` tree, and is not
committed. OpenCode did not create replacement artwork for this set.

Each image is auto-oriented, resized to 512 x 512 without cropping, stripped of
metadata and encoded as WebP at quality 80. The white, square compositions are
intended for circular category images with the Arabic name below. Encoded sizes
are in bytes.

| File | Bytes | Visual Content |
| --- | ---: | --- |
| `grocery.webp` | 13,838 | Supermarket basket with groceries and a shopping bag. |
| `pharmacy.webp` | 7,902 | First-aid case, medicine bottles, boxes and capsules. |
| `vegetables.webp` | 12,388 | Leafy greens, carrots, tomatoes, cucumber and aubergine. |
| `restaurant.webp` | 11,428 | Burger, pizza slice and a soft drink. |
| `nuts.webp` | 10,886 | Snack bag, popcorn and mixed nuts. |
| `bakery.webp` | 10,386 | Baguettes, bread loaf, croissant and a round bun. |
| `dairy.webp` | 8,258 | Milk bottle and carton, cheese and yogurt. |
| `care.webp` | 6,856 | Personal-care bottles, cream, soap and a towel. |
| `other.webp` | 6,056 | Shopping bag with assorted products and a gift box. |

## Shipping Cards

These four original illustrations were authored for Tawseel / 3alsaree3 Biala
by OpenCode using custom SVG geometry, gradients and shadows, then rasterized
with sharp to WebP (quality 84). No stock images, external artwork, fonts or
third-party illustration assets were used. No external artwork attribution is
required.

All four are 480 x 320 pixels (3:2), with warm opaque backgrounds, no text and
large objects intended for image-led shipping cards.

| File | Bytes | Visual Content |
| --- | ---: | --- |
| `shipping-local.webp` | 6,182 | Parcel-carrying green scooter, neighborhood buildings and a location pin for inside Biala. |
| `shipping-outside.webp` | 5,652 | Green parcel van, road, distant buildings and a dotted route to a location pin for outside Biala. |
| `shipping-send.webp` | 3,760 | Cardboard parcel with a clear green up arrow for sending a shipment. |
| `shipping-receive.webp` | 3,372 | Cardboard parcel with a clear green down arrow for receiving a shipment. |

All thirteen outputs were visually inspected and their format, dimensions and
size budget checked. They are bundled by the existing `assets/images/` manifest
entry. Physical-device verification remains separate from mocked widget tests.
