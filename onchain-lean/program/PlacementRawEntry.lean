import PlacementRawShape

namespace Program.PlacementRawEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput BankObserved
open BankTable (descriptor member Data)
open PlacementRoute (headers)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {i n : Nat}
open PlacementRawShape (Shape)
open PlacementBankInput (slots rows)
open PlacementRefusal (Rejected)
open PlacementBankEntry (Admit)

/-- The serialization and stack bounds alone suffice to rule out a bad
prefix. In particular this result requires no address-service contract. -/
theorem malformed (h : BankObserved.Input s p xs len) (space : 752 ≤ s.stackSp.toNat)
    (bad : ¬ Shape xs (receiver s p xs len)) : Rejected s p height := by
  by_cases many : 10 ≤ xs.length
  · by_cases valid : ∃ b, PlaceShape.Format (BankWire.message s p xs len) b
    · obtain ⟨b,fmt⟩ := valid
      cases ok : headers p len xs s with
      | err code v => exact ⟨code,v,PlacementRefusal.fixedFailure h.wire h.low many fmt height ok⟩
      | ok _ v => exact (bad (PlacementRawShape.required h space many ok).1).elim
    · exact ⟨_,s,PlacementFormat.invalid h.wire h.low many (fun b fmt => valid ⟨b,fmt⟩) height,rfl⟩
  · exact ⟨_,s,PlacementRoute.few h.wire (Nat.lt_of_not_ge many) height,rfl⟩

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) : Prop where
  bank : BankObserved.Input s p xs len
  space : 752 ≤ s.stackSp.toNat
  receiverId : BankWire.program s p xs len = e.runtime.clearing
  passive : Shape xs (receiver s p xs len) → ∀ i, 1 ≤ i → i ≤ 8 → (descriptor xs i).isExecutable = 0
  lookup : 10 ≤ xs.length → Shape xs (receiver s p xs len) →
    PlacementBank.Responses s (slots p xs len) e (rows s p xs)

def Required (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  10 ≤ xs.length ∧ Shape xs (receiver s p xs len)

variable (h : Runtime s p xs len e)
include h

theorem input (yes : Required s p xs len) : PlacementBankInput.Input s p xs len e := by
  obtain ⟨many,sh⟩ := yes
  exact ⟨h.bank.wire,h.bank.low,h.space,h.receiverId,many,PlacementRawShape.original sh,
    ⟨by omega,sh.dom.width,h.passive sh 1 (by decide) (by decide)⟩,
    ⟨by omega,sh.sig.width,h.passive sh 2 (by decide) (by decide)⟩,
    ⟨by omega,sh.market.width,h.passive sh 3 (by decide) (by decide)⟩,
    ⟨by omega,sh.status.width,h.passive sh 4 (by decide) (by decide)⟩,
    ⟨by omega,sh.risk.width,h.passive sh 5 (by decide) (by decide)⟩,
    ⟨by omega,sh.layout.width,h.passive sh 6 (by decide) (by decide)⟩,
    ⟨by omega,sh.ma.width,h.passive sh 7 (by decide) (by decide)⟩,
    ⟨by omega,sh.exec.width,h.passive sh 8 (by decide) (by decide)⟩,
    h.lookup many sh⟩

theorem accepted : PlacementEntry.run p height s = .ok () u ↔
    Required s p xs len ∧ ∃ b, Admit e s p xs len height b ∧
      ∀ t, headers p len xs s = .ok () t →
        Frame s t 752 ∧ PlacementRoute.commit p len xs b t = .ok () u := by
  constructor
  · intro ok
    obtain ⟨many,_,_,step⟩ := (PlacementFormat.accepted h.bank.wire h.bank.low).mp ok
    obtain ⟨_,_,fixed,_⟩ := (bind_ok_iff ..).mp step
    have yes : Required s p xs len :=
      ⟨many,(PlacementRawShape.required h.bank h.space many fixed).1⟩
    exact ⟨yes,(PlacementBankEntry.accepted (input h yes)).mp ok⟩
  · rintro ⟨yes,tail⟩
    exact (PlacementBankEntry.accepted (input h yes)).mpr tail

theorem rejected (bad : ¬ (Required s p xs len ∧ ∃ b, Admit e s p xs len height b)) :
    Rejected s p height := by
  by_cases many : 10 ≤ xs.length
  · by_cases shape : Shape xs (receiver s p xs len)
    · have yes : Required s p xs len := ⟨many,shape⟩
      exact PlacementBankEntry.rejected (input h yes) (fun b gate => bad ⟨yes,b,gate⟩)
    · exact malformed h.bank h.space shape
  · exact ⟨_,s,PlacementRoute.few h.bank.wire (Nat.lt_of_not_ge many) height,rfl⟩

end Program.PlacementRawEntry
