import CancelFinal

namespace Program.CancelPosted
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

open CancelFinal (Changed after)

structure Posted (s t : SvmState) (p : Ptr) (row : Raw) (revision total : Ptr)
    (expired packed : Bool) : Prop where
  effect : Changed row (after row revision expired packed) revision expired
  receipt : Result s t p (after row revision expired packed).data (terms row) total
  cleared : held (after row revision expired packed) (terms (after row revision expired packed)) = 0
  terminal : active (atOffset p (terms (after row revision expired packed))) t = .err 6025 t

variable (im : BytesAt s p row.data) (len : row.data.length = 390)
    (codec : Codec row) (above : s.stackSp.toNat ≤ p.toNat) (room : 232 ≤ s.stackSp.toNat)
include im len codec above room

theorem write (revision total : Ptr) (expired packed : Bool) :
    ∃ t, signal p (atOffset p (terms row)) revision total expired packed s = .ok () t ∧
      Posted s t p row revision total expired packed := by
  have first : 201 ≤ terms row := Nat.le_add_right ..
  obtain ⟨t,op,out⟩ := CancelReceipt.persists im len first (IndividualRead.room codec)
    above room revision total expired packed
  have changed := CancelFinal.change len codec revision expired packed
  exact ⟨t,op,changed,out,(CancelFinal.noHold changed).1,
    CancelFinal.cannotRepeat changed codec out.bytes⟩

theorem resultOf (op : signal p (atOffset p (terms row)) revision total expired packed s = .ok () t) :
    Posted s t p row revision total expired packed := by
  obtain ⟨u,run,out⟩ := write im len codec above room revision total expired packed
  rw [run] at op
  cases op
  exact out

end Program.CancelPosted
