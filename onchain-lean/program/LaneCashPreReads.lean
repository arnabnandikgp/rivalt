import LaneCashPlacementBounds

namespace Program.LaneCashPreReads
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankTable (record)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashSerialInput (data)
open LaneCashGeometry (Sizes)
open BankWithdrawalLayout (zone)
open BankWithdrawalTable (tailRows)
open LaneCashPriorState (Prior)
open LaneCashOldFrame (Outside)
open LaneCashPlacementBounds (tail above beforeMargin)
variable {s t z : SvmState} {rt : LaneCashHost.Runtime} {p len ctx j pid : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i used : Nat} {k : Key} {older : List Key}
    {h : Input s p len xs keys}

variable (init : Started s z p len ctx xs keys rt.venue used h)
    (pre : Prior (zone (table h) keys) z t ctx (data p xs 5) (fixedRows s p xs)
      (tailRows s p xs) rt.venue older)

include init pre

theorem stable (j : Ptr) (ge : 0x400000000 ≤ j.toNat) : t.mem j = s.mem j := by
  have hi := init.bank.low
  have level := congrArg UInt64.toNat init.level
  have lo : s.stackSp.toNat ≤ 0x400000000 := h.wire.low
  exact (pre.keep j (by omega) (by unfold Outside;omega)).trans (init.frame.keep j (by omega))

theorem control :
    t.readU64 ctx = OwnerPair.program p xs len ∧ t.readU64 (ctx+8) = accPtr p xs 1 ∧
    WideMemory.value t (ctx+112) = 0 ∧ ObserveTime.Values t (ctx+40) rt.venue.clock := by
  have hi := init.bank.low
  have level := congrArg UInt64.toNat init.level
  have off : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have stamp : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have loss : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  refine ⟨Eq.trans ?_ init.ptrs.program,Eq.trans ?_ init.ptrs.domain,
    Eq.trans ?_ init.empty.sums.losses,init.time.preserved (by omega) ?_⟩
  · exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => pre.keep _ (by omega) (by unfold Outside;omega))
  · exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => pre.keep _ (by omega) (by unfold Outside;omega))
  · exact WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge lt => pre.keep _ (by omega) (by unfold Outside;omega))
  · intro j ge lt
    exact pre.keep _ (by omega) (by unfold Outside;omega)

theorem reads (sz : Sizes (fixedRows s p xs)) :
    LaneCashTerms.Reads t ctx (data p xs 5) (data p xs 4) (data p xs 6) (fixedRows s p xs) := by
  have lo := h.enough
  have readAt (i : Nat) (hi : i < xs.length) : BytesAt t (data p xs i) (record s p xs i).data := by
    have low := above (table h) hi
    exact FundEvent.move (BankTable.slot (table h) hi).data
      (fun j ge _ => stable init pre j (Nat.le_trans low ge))
  have ok := pre.valid
  simp only [LaneCashPrior.valid,Bool.and_eq_true] at ok
  refine ⟨(control init pre).2.2.1,readAt 4 (by omega),by rw [sz.lane];decide,
    above (table h) (by omega),readAt 6 (by omega),by rw [sz.budget];decide,
    above (table h) (by omega),ok.1.1.2,ok.1.1.1⟩

theorem pointers (sz : Sizes (fixedRows s p xs)) :
    LaneCashPointers.Pointers t ctx (data p xs 3) (data p xs 5) := by
  obtain ⟨pid,domain,_⟩ := control init pre
  constructor
  · rw [pid]
    exact (tail (table h) h.canonical h.enough sz).1
  · rw [domain]
    exact beforeMargin (table h) h.enough

end Program.LaneCashPreReads
