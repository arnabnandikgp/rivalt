import PlacementMarketGate
import PlacementWireReceipt

namespace Program.PlacementMarketRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space)
open PlacementExposure (Reads)
open PlacementAppend (Balance)
open PlacementGateTerms (Rows)
open PlacementPricing (expected)
open Portfolio (Row)
open PlacementBudgetRead (output)
variable {s : SvmState} {ctx slot ix a : Ptr} {pre post : List Row} {x : Row}

def amount (s : SvmState) (ctx ix a cash prior : Ptr) (pre post : List Row) (x : Row) :=
  expected cash 0 prior (s.readU64 (ix+84)) (s.readU64 (ix+68)) (s.readU64 (ix+11))
    (s.readU64 (ix+108)) (s.mem (ix+67) == 1)
    (s.mem (a+213) != 0 || s.readU64 (ctx+16) != 0) (s.mem (ix+10) == 1) pre post x

structure Footprint (s t : SvmState) (ctx : Ptr) : Prop where
  lower : t.stackSp.toNat+96 ≤ s.stackSp.toNat
  upper : s.stackSp.toNat ≤ t.stackSp.toNat+144
  keep : ∀ j : Ptr, (ctx+160).toNat+96 ≤ j.toNat → t.mem j = s.mem j
  trace : traceOf t = traceOf s

theorem run (room : 144 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ (ctx+160).toNat)
    (b : Balance s (ctx+160) (pre ++ post)) (data : Reads s (ctx+160) slot a x)
    (ok : Rows (pre ++ x::post)) (ix cash prior : Ptr) :
    ∃ t, Footprint s t ctx ∧ PlacementMarkets.price ctx slot ix a cash prior s =
      output t (amount s ctx ix a cash prior pre post x) := by
  let d := s.stackSp-96
  let u := { s with stackSp := d }
  have pos : d.toNat+96 = s.stackSp.toNat := by
    unfold d
    rw [u64_sub_toNat_noWrap (by change 96 ≤ s.stackSp.toNat;omega),show (96:Ptr).toNat = 96 by rfl]
    omega
  have h : Space (ctx+160) := by
    have := data.area.riskLo
    have := data.area.riskHi
    unfold Space;omega
  have saved : Balance u (ctx+160) (pre ++ post) := ⟨b.weighted,b.debit⟩
  have row : Reads u (ctx+160) slot a x :=
    ⟨data.area,⟨data.fields.leg,data.fields.index⟩,data.price,data.rate⟩
  obtain ⟨t,fr,op⟩ := PlacementMarketGate.run (d:=d) h (by omega) saved row
    (show 48 ≤ d.toNat by omega) (Nat.le_refl _) ok cash 0 prior (s.readU64 (ix+84)) (s.readU64 (ix+68))
    (s.readU64 (ix+11)) (s.readU64 (ix+108)) (s.mem (ix+67) == 1)
    (s.mem (a+213) != 0 || s.readU64 (ctx+16) != 0) (s.mem (ix+10) == 1)
  have lo : t.stackSp.toNat ≤ d.toNat := fr.level
  have hi : d.toNat ≤ t.stackSp.toNat+48 := fr.use
  refine ⟨t,⟨by omega,by omega,fr.keep,fr.quiet⟩,?_⟩
  exact op

end Program.PlacementMarketRead
