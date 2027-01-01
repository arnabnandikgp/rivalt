import CancelDistinctFinal

namespace Program.CancelOncePosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
variable {s w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {packed : Bool}
open CancelIsolatedBank (position)
variable {z : SvmState} {ctx : Ptr}
variable {used : List Key} {layout : Raw}
open CancelRenewPosted (Posted)
variable {d : SvmState} {g : Nat}
open CancelSealPage (data)
open CancelSealArrival (Start)
open CancelSealArrival (Movement)
variable {j : Ptr}
open AccountView (dataPtr)
open CancelIsolatedIndex (cursor)
open CancelSealPage (postedBank)
open CancelRenewPage (located)
open BankTable (descriptor)
open CancelMovementBranch (target)
open PlacementSite (site)
open TickHandoff (outsidePage)
variable {ix : Nat} {a : Ptr}

theorem apart (tab : BankTable.Table s p xs len) (idx : 7+i.toNat < xs.length)
    (lt : ix < xs.length) (pos : (descriptor xs (7+i.toNat)).dataLen.toNat = 157)
    (page : (descriptor xs ix).dataLen.toNat = 4393)
    (lo : (dataPtr (cursor p xs i)).toNat ≤ j.toNat)
    (hi : j.toNat < (dataPtr (cursor p xs i)).toNat+157) :
    ¬ inSpanNat (data p xs ix) 4393 j := by
  unfold inSpanNat data
  unfold cursor at lo hi
  have left := (BankTable.bound tab idx).data
  have right := (BankTable.bound tab lt).data
  rcases Nat.lt_trichotomy ix (7+i.toNat) with le|eq|le
  · have a := BankRegion.ends tab lt le (Nat.le_of_lt idx)
    rw [GovernRoute.data,page] at a
    omega
  · subst ix
    omega
  · have a := BankRegion.ends tab idx le (Nat.le_of_lt lt)
    rw [GovernRoute.data,pos] at a
    omega

variable (h : Posted s w p len ctx i xs e packed used)
    (start : Start s w p len ctx i xs packed)
    (move : Movement s w d z p len ctx i xs e packed used g)
include h start move

theorem untouched (live : target (position s p xs i) = 1)
    (lo : (dataPtr (cursor p xs i)).toNat ≤ j.toNat)
    (hi : j.toNat < (dataPtr (cursor p xs i)).toNat+157) :
    TickPatch.outside (d.readU64 (ctx+416))
      (site (position s p xs i) (rows s p xs).layout).offset j := by
  obtain ⟨v,k,raw,acc,_,prep,picked,_,arrival,bank,_⟩ := move.live live
  obtain ⟨ix,_,lt,eq,rfl⟩ := located h.context.movement (postedBank h) start.head prep picked
  have size := arrival.size
  rw [← eq,BankTable.size] at size
  have width := h.edit.width
  rw [position,BankTable.size] at width
  rw [bank.page]
  exact outsidePage (TickCounter.layout bank.cell.data bank.cell.size bank.cell.off)
    (apart h.edit.bank h.edit.index lt width size lo hi)

end Program.CancelOncePosition
