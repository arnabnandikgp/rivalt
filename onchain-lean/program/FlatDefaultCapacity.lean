import FlatDefaultBudget
import FlatDefaultStorage

namespace Program.FlatDefaultCapacity
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open WideValue (join)
open LaneEndSigns (wordNat)
open FlatDefaultData (Data Width)
open FlatDefaultDebt (low high)
open SweepFeesMath (plus minus)
open SweepFeesEligible (load requireStep totalStep)
variable {amount : Ptr}

open FlatDefaultBudget
variable (im : Data s q msg b) (w : Width b)
include im w

theorem capacityChecked (h : amount.toNat = draw b) (ok : budget b) :
    FlatDefaultPlan.capacity (dataPtr q.pool) (dataPtr q.j) (dataPtr q.w) amount s = .ok () t ↔
      capacity b ∧ t = s := by
  have a48 : s.readU64 (dataPtr q.pool+48) = word b.pool.raw 48 :=
    OwnerRead.wordAt im.pool.bytes 48 (by have := w.pool;omega)
  have a56 : s.readU64 (dataPtr q.pool+56) = word b.pool.raw 56 :=
    OwnerRead.wordAt im.pool.bytes 56 (by have := w.pool;omega)
  have a132 : s.readU64 (dataPtr q.j+132) = word b.j.raw 132 :=
    OwnerRead.wordAt im.j.bytes 132 (by have := w.j;omega)
  have a140 : s.readU64 (dataPtr q.j+140) = word b.j.raw 140 :=
    OwnerRead.wordAt im.j.bytes 140 (by have := w.j;omega)
  have a64 : s.readU64 (dataPtr q.w+64) = word b.w.raw 64 :=
    OwnerRead.wordAt im.w.bytes 64 (by have := w.w;omega)
  have p : join (word b.pool.raw 48) (word b.pool.raw 56) = available b :=
    FlatDefaultDebt.wide im.pool.bytes 48 (by have := w.pool;omega)
  have r : join (word b.j.raw 132) (word b.j.raw 140) = prior b :=
    FlatDefaultDebt.wide im.j.bytes 132 (by have := w.j;omega)
  rw [FlatDefaultStorage.checked (by rw [h];exact (charges ok).1),a48,a56,a132,a140,a64,p,r,wordNat,h]

end Program.FlatDefaultCapacity
