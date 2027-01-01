import CancelFields

namespace Program.CancelFinal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open RestingBalance (opened held readWord status)
open CancelFunds (active release)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p expected total amount revision risk fee : Ptr}
    {row : Raw} {j : Nat} {expired : Bool}

open CancelFundsRead (Allowed fields)

open FundChunk (Chunk)
open CancelFunds (close)
variable {n : Nat} {xs ys : Bytes}

open CancelStores (image state)
open CancelSave (pad save signal)
variable {packed : Bool}

open CancelPadding (padded)

open CancelImage (saved result)
open PlaceReceipt (Result)

variable {i k : Nat}

open CancelFields (Fields keep closed)
open IndividualRead (Codec terms)

def after (row : Raw) (revision : Ptr) (expired packed : Bool) :=
  {row with data := result row.data (terms row) revision expired packed}

structure Changed (row dst : Raw) (revision : Ptr) (expired : Bool) : Prop where
  length : dst.data.length = 390
  head : dst.data.take (terms row+8) = row.data.take (terms row+8)
  offset : terms dst = terms row
  generation : word dst (terms dst) = word row (terms row)
  next : word dst (terms dst+8) = revision+1
  quantity : word dst (terms dst+16) = word row (terms row+16)
  initialRisk : word dst (terms dst+24) = word row (terms row+24)
  remaining : word dst (terms dst+32) = 0
  risk : word dst (terms dst+40) = 0
  fee : word dst (terms dst+48) = 0
  status : byte dst (terms dst+56) = if expired then 4 else 3

theorem change (len : row.data.length = 390) (codec : Codec row)
    (revision : Ptr) (expired packed : Bool) :
    Changed row (after row revision expired packed) revision expired := by
  let dst := after row revision expired packed
  have fields : Fields row.data dst.data (terms row) revision expired :=
    closed len (IndividualRead.room codec) revision expired packed
  have same : terms dst = terms row := by
    have low : 201 ≤ terms row := Nat.le_add_right ..
    have eq : Wire.read dst.data 197 4 = Wire.read row.data 197 4 :=
      keep _ _ fields.before (by omega)
    unfold terms IndividualRead.count
    rw [eq]
  refine ⟨fields.length,fields.before,same,?_,?_,?_,?_,?_,?_,?_,?_⟩
  · rw [same,word,word,keep _ _ fields.before (by omega)]
  · rw [same,word,fields.revisionAt,UInt64.ofNat_toNat]
  · rw [same,word,word,fields.placed]
  · rw [same,word,word,fields.basis]
  · rw [same,word,fields.remaining];rfl
  · rw [same,word,fields.risk];rfl
  · rw [same,word,fields.fee];rfl
  · rw [same,byte,fields.status]
    cases expired <;> rfl

theorem noHold {dst : Raw} (h : Changed row dst revision expired) :
    held dst (terms dst) = 0 ∧ ¬opened dst (terms dst) := by
  simp only [held,h.risk,h.fee,UInt64.toNat_zero,Nat.add_zero,opened,h.remaining]
  simp

theorem cannotRepeat {dst : Raw} (h : Changed row dst revision expired)
    (codec : Codec row) (im : BytesAt s p dst.data) :
    active (atOffset p (terms dst)) s = .err 6025 s := by
  have n := h.offset
  apply CancelFundsRead.inactive im _ (noHold h).2
  rw [h.length,n]
  exact IndividualRead.room codec

end Program.CancelFinal
