import CancelEntryAccount
import CancelKeeperChecked
import CancelMovementResult

namespace Program.CancelPriorGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame below)
open CollectSequence (bind refused)
open PlacementTickEntry (Aligned header)
open Venue.Release (leg)
open TickMemberFunds (allowed)
open CancelIsolatedPath (prior)
open LaneCashLeg (spent)
variable {s t u v w z : SvmState} {ctx r a l : Ptr} {ip rec layout : Raw}
    {n m : Nat}

def inspect (a : Ptr) : SolanaM Unit := do
  let q ← loadU64 a 57
  CancelKeeperRow.position (a+53) (PlacementPortfolio.size q) (q ≥ 0x8000000000000000)

def funds (a : Ptr) : SolanaM Unit := do
  let cash ← loadU64 a 45
  let fraction ← loadU64 a 149
  SolanaM.require (TickMemberFunds.test cash fraction) 6013

def Valid (ip rec layout : Raw) :=
  Portfolio.validLeg (leg ip) = true ∧ allowed (word ip 45) (word ip 149) ∧ Aligned rec layout

def check (a r l : Ptr) : SolanaM Unit := do
  inspect a
  funds a
  header r l

theorem parts (ctx r a l : Ptr) :
    prior ctx r a l = (do check a r l;Tick.before ctx r a l : SolanaM Unit) := by
  simp only [prior,check,inspect,funds,TickMemberFunds.test,header,GovernRole.assoc]

theorem amount (im : BytesAt s a ip.data) (len : ip.data.length = 157) :
    funds a s = .ok () t ↔ allowed (word ip 45) (word ip 149) ∧ t = s := by
  rw [funds,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),require_ok_iff,
    TickMemberFunds.exact,
    show s.readU64 (a+45) = word ip 45 from OwnerRead.wordAt im 45 (by omega),
    show s.readU64 (a+149) = word ip 149 from OwnerRead.wordAt im 149 (by omega)]

theorem position (im : BytesAt s a ip.data) (len : ip.data.length = 157)
    (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ a.toNat) :
    GovernCheck.Spec s (inspect a s) (spent s a) (Portfolio.validLeg (leg ip) = true) := by
  have cap := im.fits
  have pos : (a+53).toNat = a.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have space : CollectMagnitudes.Space s (a+53) := ⟨room,by omega,by omega⟩
  have qty : (CollectLeg.size (s.readU64 (a+57))).toNat = (CollectLeg.leg s (a+53)).q.natAbs := by
    rw [show a+57 = a+53+4 by rw [UInt64.add_assoc];rfl]
    exact (CollectLeg.quantity (s.readU64 (a+53+4))).1
  have ok (y : SvmState) : inspect a s = .ok () y ↔ LaneCashLeg.inspect a s = .ok () y := by
    rw [inspect,LaneCashLeg.inspect,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)]
    have eq : PlacementPortfolio.size (s.readU64 (a+57)) = CollectLeg.size (s.readU64 (a+57)) := by
      simp only [PlacementPortfolio.size,CollectLeg.size,CollectLeg.short,decide_eq_true_eq]
    rw [eq]
    exact CancelKeeperChecked.agrees space qty
  have spec := PlacementTickEntry.leg im len room above
  exact ⟨(exists_congr ok).trans spec.iff,fun y op => spec.frame y ((ok y).mp op)⟩

theorem cost (s : SvmState) (a : Ptr) : spent s a ≤ 48 := by
  unfold spent CollectPosition.used
  split <;> decide

end Program.CancelPriorGate
