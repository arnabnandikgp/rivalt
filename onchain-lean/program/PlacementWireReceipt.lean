import PlacementWireImage

namespace Program.PlacementWireReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Layout)
open PlacementExposure (Reads)
open Portfolio (Row validLeg)
open GovernInput (Frame)
open CollectSequence (bind refused)
variable {s t : SvmState} {p slot a ix cash prior : Ptr} {x : Row} {msg snap : Bytes}
open PlacementWireImage (Bank row)
open PlacementWireQuote (amount)
open PlacementBudgetRead (output)
variable {risk : Raw} {raw : Bytes}

def expected (msg raw : Bytes) (risk : Raw) (cash prior : Ptr) :=
  PlacementCharge.quote msg cash.toNat prior.toNat [] [] (row raw risk)
    (PlaceShape.bit risk.data 213 != 0)

def finish (t : SvmState) (q : Option (Int × Int)) :=
  output t (q.map Prod.snd)

/-- For a supplied sibling balance and cash, binding the complete
position and risk bytes suffices. Both paths preserve every account
byte and the attempt trace and use at most 192 bytes of scratch. -/
theorem run (h : Bank s slot a ix raw msg risk) (cash prior : Ptr) :
    ∃ t k, 96 ≤ k ∧ k ≤ 192 ∧ Frame s t k ∧
      PlacementFlat.wire slot ix a cash prior s = finish t (expected msg raw risk cash prior) := by
  obtain ⟨t,k,lo,hi,fr,done⟩ := PlacementWireResult.run h.input cash prior
  refine ⟨t,k,lo,hi,fr,?_⟩
  rw [done,finish,expected,PlacementWireResult.quote h.marketId]
  cases amount msg risk.data cash prior (row raw risk) <;> rfl

theorem refused (h : Bank s slot a ix raw msg risk) :
    (∃ t, PlacementFlat.wire slot ix a cash prior s = .err 6012 t) ↔
      expected msg raw risk cash prior = none := by
  obtain ⟨t,_,_,_,_,op⟩ := run h cash prior
  cases q : expected msg raw risk cash prior <;> simp [op,q,finish,output]

theorem approved (h : Bank s slot a ix raw msg risk) (n : Ptr) :
    (∃ t, PlacementFlat.wire slot ix a cash prior s = .ok n t) ↔
      ∃ charge, PlacementCharge.Accepted msg cash.toNat prior.toNat [] [] (row raw risk)
        (PlaceShape.bit risk.data 213 != 0) charge n.toNat := by
  obtain ⟨t,_,_,_,_,op⟩ := run h cash prior
  simp only [← PlacementCharge.exactQuote]
  change _ ↔ ∃ charge, expected msg raw risk cash prior = some (charge,(n.toNat : Int))
  cases q : expected msg raw risk cash prior with
  | none => simp [op,q,finish,output]
  | some pair =>
    obtain ⟨riskCost,total⟩ := pair
    have bounds := PlacementCharge.funded q
    have fits : 0 ≤ total ∧ total.toNat < 2^64 := by omega
    simp only [op,q,finish,Option.map_some,output,SvmStep.ok.injEq,Option.some.injEq,Prod.mk.injEq]
    simp only [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt fits.2]
    constructor
    · rintro ⟨_,eq,_⟩
      exact ⟨riskCost,rfl,by omega⟩
    · rintro ⟨_,_,eq⟩
      exact ⟨t,by omega,rfl⟩

end Program.PlacementWireReceipt
