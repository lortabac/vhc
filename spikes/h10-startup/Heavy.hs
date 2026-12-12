-- A bit more than Hello: printf, read at Int and Double, show.
import Text.Printf (printf)

main :: IO ()
main = do
  let n = read "42" :: Int
      d = read "2.5" :: Double
  printf "%d %.3f %s\n" n d (show [n, n + 1, n + 2])
