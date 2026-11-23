-- b-lens (P/S03.T07): diagrams-lib's lens-based API rendered by diagrams-svg.
-- Each round builds a diagram of N cells from seed r (polygons, stars,
-- wedges, splines, offset/expanded trails, gradients, text, arrows between
-- named cells, path intersections), renders it to SVG in memory and folds
-- the bytes into an FNV-1a hash. Prints counts, bytes and the hash.
module Main (main) where

import Data.Bits (shiftR, xor)
import qualified Data.ByteString.Lazy as BL
import Data.List.NonEmpty (NonEmpty (..))
import qualified Data.Text as T
import Data.Word (Word64)
import Diagrams.Backend.SVG (Options (SVGOptions), SVG (..), idPrefix)
import Diagrams.Prelude
import Diagrams.TwoD.Offset (expandCap, expandJoin, expandTrail', offsetJoin, offsetTrail')
import Graphics.Svg.Core (renderBS)
import Numeric (showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import Text.Read (readMaybe)

type Dia = QDiagram SVG V2 Double Any
type Shape = Path V2 Double

-- rnd s i k: a number from seed s, item i, field k (splitmix64's
-- finaliser, no state). Same as b-generic-aeson.
rnd :: Word64 -> Int -> Int -> Word64
rnd s i k = mix (s * 0x9e3779b97f4a7c15 + fromIntegral i * 0xbf58476d1ce4e5b9
                 + fromIntegral k * 0x94d049bb133111eb)

mix :: Word64 -> Word64
mix z0 = z3
  where z1 = (z0 `xor` (z0 `shiftR` 30)) * 0xbf58476d1ce4e5b9
        z2 = (z1 `xor` (z1 `shiftR` 27)) * 0x94d049bb133111eb
        z3 = z2 `xor` (z2 `shiftR` 31)

-- in [0, n)
pick :: Word64 -> Int -> Int -> Int -> Int
pick s i k n = fromIntegral (rnd s i k `mod` fromIntegral n)

-- a dyadic Double in [0, m/64)
dy :: Word64 -> Int -> Int -> Int -> Double
dy s i k m = fromIntegral (pick s i k m) / 64

pal :: [Colour Double]
pal = [crimson, steelblue, seagreen, orange, purple, teal, gold, slategray]

tint :: Word64 -> Int -> Int -> Colour Double
tint s i k = pal !! pick s i k (length pal)

-- an open line of 3 or 5 steps. Each coordinate is odd/128, so no step
-- is zero and the line never ends where it starts.
wiggle :: Word64 -> Int -> Int -> Trail' Line V2 Double
wiggle s i k = fromOffsets [ r2 (o (2 * j), o (2 * j + 1))
                           | j <- [0 .. 2 + 2 * pick s i (k * 32 + 31) 2] ]
  where o j = fromIntegral (2 * pick s i (k * 32 + j) 64 + 1) / 128 - 0.5

-- m points near a regular polygon, never two on the same spot
near :: Word64 -> Int -> Int -> [P2 Double]
near s i m = zipWith (.+^) (regPoly m 1)
  [ r2 (dy s i (10 + 2 * j) 24 - 0.1875, dy s i (11 + 2 * j) 24 - 0.1875) | j <- [1 .. m] ]

shape :: Word64 -> Int -> Shape
shape s i = case pick s i 0 10 of
  0 -> polygon (with & polyType .~ PolyRegular (3 + pick s i 1 6) (0.5 + dy s i 2 32)
                     & polyOrient .~ OrientH)
  1 -> star (StarSkip (2 + pick s i 1 2)) (regPoly (7 + pick s i 2 4) 1)
  2 -> wedge (0.6 + dy s i 1 32) (rotate (ang 2) xDir) (ang 3)
  3 -> annularWedge 1 (0.25 + dy s i 1 24) (rotate (ang 2) xDir) (ang 3)
  4 -> roundedRect' (0.8 + dy s i 1 64) (0.6 + dy s i 2 64)
         (with & radiusTL .~ dy s i 3 16 & radiusBR .~ negate (dy s i 4 12))
  5 -> cubicSpline True (near s i 6)
  6 -> case near s i 5 of
         p : ps -> bspline (p :| ps)
         [] -> mempty
  7 -> expandTrail' (with & expandJoin .~ LineJoinMiter & expandCap .~ LineCapRound)
         (0.05 + dy s i 1 8)
         (adjust (wrapLine (wiggle s i 2)) (with & adjMethod .~ ByParam 0.1 & adjSide .~ Both)
            `at` origin)
  8 -> pathFromLocTrail (offsetTrail' (with & offsetJoin .~ LineJoinRound)
         (fromIntegral (1 + pick s i 1 8) / 64)
         (wrapLoop (closeLine (wiggle s i 2)) `at` origin))
  _ -> mconcat (explodeTrail (wrapLoop (glueLine (wiggle s i 2)) `at` origin))
  where ang k = fromIntegral (1 + pick s i k 20) / 24 @@ turn

-- the look of a cell's main shape
deco :: Word64 -> Int -> Dia -> Dia
deco s i d = case pick s i 42 6 of
  0 -> d # fc (tint s i 43)
  1 -> d # fillTexture (mkLinearGradient stops (p2 (-1, 0)) (p2 (1, 0)) GradPad)
  2 -> d # fillTexture (mkRadialGradient stops (p2 (0, 0)) 0.1 (p2 (0, 0)) 1 GradReflect)
  3 -> d # fc (tint s i 43) # opacity 0.75 # dashingO [4, 2] 0
  4 -> d # fc (tint s i 43) # rotateBy (dy s i 44 32) # shearX 0.25
  _ -> d # fc (tint s i 43) # reflectAbout origin (rotate (1 / 8 @@ turn) xDir)
  where stops = mkStops [(tint s i 45, 0, 1), (tint s i 46, 1, 0.5)]

-- one cell: shape i over a dashed, shifted shape i+1, with a dot on each
-- point where the two cross. Also gives the number of those points.
cell :: Word64 -> Int -> (Dia, Int)
cell s i = (extra (body <> dots <> ghost) # withEnvelope (square 2.2 :: Shape) # named i, length ps)
  where
    p = shape s i
    q = shape s (i + 1) # translateX 0.6
    ps = intersectPointsP p q
    body = deco s i (stroke p # lwO (1 + dy s i 40 128) # lc (tint s i 41))
    ghost = stroke q # lc lightgray # lwO 0.5 # dashingO [2, 2] 0
    dots = atPoints ps [ circle 0.04 # fc (if pt ^. _x > 0 then red else blue) # lw none
                       | pt <- ps ]
    extra d
      | i `mod` 11 == 0 = d # clipBy (square 1.2)
      | i `mod` 7 == 0 = text (show i) # fontSizeO 8 <> d
      | otherwise = d

-- n cells in rows of w, w*w >= n
grid :: Word64 -> Int -> (Dia, Int)
grid s n = (vsep 0.5 (map row (chunks cs)) # centerXY, sum hs)
  where
    (cs, hs) = unzip [ cell s i | i <- [1 .. n] ]
    w = until (\k -> k * k >= n) (+ 1) 1
    row = cat' unitX (with & sep .~ 2.5 & catMethod .~ Distrib)
    chunks [] = []
    chunks xs = let (a, b) = splitAt w xs in a : chunks b

-- n/4 arrows between random cells (never a cell to itself)
links :: Word64 -> Int -> Dia -> (Dia, Int)
links s n d0 = (foldr link d0 ks, length ks)
  where
    ks = [1 .. n `div` 4]
    link k = connectOutside' (aopts k) i j
      where i = 1 + pick s k 300 n
            j = 1 + (i + pick s k 301 (n - 1)) `mod` n :: Int
    aopts k = with & arrowHead .~ dart & headLength .~ local 0.15
                   & shaftStyle %~ (lw thin . lc grey)
                   & arrowShaft .~ arc' 1 xDir (fromIntegral (2 * pick s k 302 8 - 7) / 48 @@ turn)

border :: Dia -> Dia
border d = (d <> stroke (boundingRect d :: Shape) # lc black # lwO 2) # pad 1.05

toSvg :: Int -> Dia -> BL.ByteString
toSvg r d = renderBS (renderDia SVG opts d)
  where opts = SVGOptions (dims2D 1600 1200) Nothing T.empty [] True
                 & idPrefix .~ T.pack ('r' : show r ++ "-")

-- bytes, '<' count, hash
data Scan = Scan !Int !Int !Word64

scan :: Word64 -> BL.ByteString -> Scan
scan h0 = BL.foldl' f (Scan 0 0 h0)
  where f (Scan b e h) c = Scan (b + 1) (if c == 60 then e + 1 else e)
                                ((h `xor` fromIntegral c) * 0x100000001b3)

-- svgs, cells, arrows, hits, bytes, elems, hash
data Acc = Acc !Int !Int !Int !Int !Int !Int !Word64

oneRound :: Int -> Acc -> Int -> Acc
oneRound n (Acc k c a hs b e h) r = Acc (k + 1) (c + n) (a + na) (hs + nh) (b + db) (e + de) h'
  where
    s = fromIntegral r :: Word64
    (g, nh) = grid s n
    (d, na) = links s n g
    Scan db de h' = scan h (toSvg r (border d))

run :: Int -> Int -> Acc
run rounds n = go 1 (Acc 0 0 0 0 0 0 0xcbf29ce484222325)
  where go r acc | r > rounds = acc
                 | otherwise = go (r + 1) $! oneRound n acc r

main :: IO ()
main = do
  args <- getArgs
  case mapM readMaybe args of
    Just [r, n] | r > 0, n > 0 -> do
      let Acc k c a hs b e h = run r n
      putStrLn (unwords [ "svgs", show k, "cells", show c, "arrows", show a, "hits", show hs
                        , "bytes", show b, "elems", show e, "fnv", showHex h "" ])
    _ -> hPutStrLn stderr "usage: b-lens ROUNDS N" >> exitFailure
