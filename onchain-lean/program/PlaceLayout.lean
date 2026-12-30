import PlaceStore
import RouteAccepted

namespace Program.PlaceLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerInitRule (part)
open Governance (asBytes)

def header (margin financial signer : Key) (id : UInt64) (bump : UInt8) : Bytes :=
  [125,151,65,43,90,207,190,104,7,bump] ++ asBytes margin ++ encode 8 id.toNat ++
    asBytes financial ++ asBytes signer

def intent (msg : Bytes) : Bytes :=
  part msg 28 32 ++ part msg 61 7 ++ part msg 8 20 ++ part msg 76 8 ++
    part msg 124 (20+PlaceShape.rows msg*44)

def balances (gen revision qty risk fee : UInt64) : Bytes :=
  encode 8 gen.toNat ++ encode 8 revision.toNat ++ encode 8 qty.toNat ++
    encode 8 risk.toNat ++ encode 8 qty.toNat ++ encode 8 risk.toNat ++ encode 8 fee.toNat ++ [1]

def placed (msg : Bytes) (margin financial signer : Key) (id gen revision risk : UInt64)
    (bump : UInt8) : Bytes :=
  header margin financial signer id bump ++ intent msg ++
    balances gen revision (PlaceTerms.word msg 68) risk (PlaceTerms.word msg 84)

theorem count {msg : Bytes} (ok : PlaceTerms.Policy msg) :
    1 ≤ PlaceShape.rows msg ∧ PlaceShape.rows msg ≤ 3 := by
  have h := ok.2
  unfold RestingRows.Valid at h
  split at h <;> first | contradiction | omega

theorem widthOf {msg : Bytes} {packed : Bool} (fmt : PlaceShape.Format msg packed)
    (margin financial signer : Key) (id gen revision risk : UInt64) (bump : UInt8) :
    (placed msg margin financial signer id gen revision risk bump).length =
      258 + PlaceShape.rows msg*44 := by
  have bound := PlaceShape.fits fmt
  have whole := fmt.2.2
  unfold PlaceShape.revision at whole
  simp only [placed,header,intent,balances,List.length_append,List.length_cons,
    List.length_nil,asBytes,width,part,List.length_take,List.length_drop]
  omega

end Program.PlaceLayout
