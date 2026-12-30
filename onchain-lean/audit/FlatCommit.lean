import PlacementPosting

/-! Replay from the first account write on the flat, no-tick path.
The only non-byte inputs are the format, remaining-account count and
outputs of the Lean account reader and pricing checks. -/
open LeanSVM Program

def commit (ma r pos dst margin signer ix siblings risk total : Ptr)
    (packed complete : Bool) : SolanaM Unit := do
  let n ← loadU32 ix 140
  let tail := ix+144+44*n.toUInt64
  let rev ← loadU64 tail 0
  let id ← if packed then loadU64 tail 8 else loadU64 dst 42
  let gen ← loadU64 ix 108
  let bump ← loadU8 dst 9
  -- PackedPick returns a new logical row even over terminal bytes.
  let opening ← if packed then pure (rev == 0) else do
    let m ← loadU32 dst 197
    pure ((← loadU8 (dst+201+44*m.toUInt64) 56) == 0)
  let slot := if packed then pos+53 else ma+154
  let aggregate ← if packed then loadU64 slot 84 else loadU64 ma 91
  SolanaM.require (siblings <= aggregate && siblings <= total && rev != 0xffffffffffffffff) 6013
  if !packed then
    let count ← loadU32 ma 150
    if count == 0 then PlacementPosting.first ma (← loadU32 ix 63)
  PlacementPosting.book ma r slot (aggregate-siblings) (total-siblings) total packed
    opening complete
  PlacementPosting.write dst ix margin r signer id gen (rev+1) risk total bump packed

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (kind::n::mask::siblings::risk::total::items) :=
        line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "missing posting inputs")
    let data := (items.map UInt8.ofNat).toArray
    let packed := kind == 1
    let size := if packed then 157+6349 else 390
    if kind > 1 || n > 64 || data.size < 1698+124+size+64+152 ||
        [mask,siblings,risk,total].any (· >= 2^64) then
      throw (IO.userError "bad bank")
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => data[(ptr-4096).toNat]?.getD 0 }
    let signer : Ptr := 4096
    let margin := signer+32
    let ma := margin+32
    let r := ma+1698
    let pos := r+124
    let dst := if packed then pos+157 else pos
    let ix := pos+UInt64.ofNat size
    let complete := PlacementExtras.complete (UInt64.ofNat n) (UInt64.ofNat mask)
    let result := commit ma r pos dst margin signer ix (UInt64.ofNat siblings)
      (UInt64.ofNat risk) (UInt64.ofNat total) packed complete s
    let (code, t) := match result with
      | .ok _ t => (0, t)
      | .err e t => (e, t)
    let visible := if code == 0 then t else s
    IO.println code
    IO.println (LogData.encode ((List.range data.size).map fun i => visible.mem (signer+UInt64.ofNat i)))
    IO.println (String.intercalate "|" t.logs)
