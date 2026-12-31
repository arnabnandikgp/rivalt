import PlacementBankInput

namespace Program.PlacementBankEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open BankTable (descriptor member Data)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}
open PlacementBankInput PlacementRoute
open PlacementRefusal (Rejected)
open PlaceShape (Format)

def Admit (e : Env) (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len height : Ptr)
    (packed : Bool) :=
  Format (BankWire.message s p xs len) packed ∧
  PlacementBankCheck.Rule e (rows s p xs) ∧
  PlacementAccess.Allowed height.toNat xs.length (rows s p xs).ma packed

variable (h : Input s p xs len e)
include h

theorem continued (fmt : Format (BankWire.message s p xs len) packed)
    (ok : headers p len xs s = .ok () t) :
    PlacementEntry.run p height s = .ok () u ↔
      Admit e s p xs len height packed ∧ commit p len xs packed t = .ok () u := by
  have got := (fixed h).iff.mp ⟨t,ok⟩
  have fr := (fixed h).frame t ok
  have im := after (images h).ma fr
  rw [PlacementAccess.success h.wire h.low h.many fmt ok im.bytes (images h).maSize]
  simp only [Admit,fmt,got,true_and]

/-- A continuation proof needs only the state after successful headers.
The forward direction also supplies the actual scratch frame. -/
theorem accepted : PlacementEntry.run p height s = .ok () u ↔
    ∃ b, Admit e s p xs len height b ∧ ∀ t, headers p len xs s = .ok () t →
      Frame s t 752 ∧ commit p len xs b t = .ok () u := by
  constructor
  · intro ok
    obtain ⟨_,b,fmt,step⟩ := (PlacementFormat.accepted h.wire h.low).mp ok
    obtain ⟨_,t,pre,_⟩ := (bind_ok_iff ..).mp step
    exact ⟨b,((continued h fmt pre).mp ok).1,fun v got =>
      ⟨(fixed h).frame v got,((continued h fmt got).mp ok).2⟩⟩
  · rintro ⟨b,gate,tail⟩
    obtain ⟨t,ok⟩ := (fixed h).iff.mpr gate.2.1
    exact (continued h gate.1 ok).mpr ⟨gate,(tail t ok).2⟩

theorem rejected (no : ∀ b, ¬ Admit e s p xs len height b) :
    Rejected s p height := by
  by_cases valid : ∃ b, Format (BankWire.message s p xs len) b
  · obtain ⟨b,fmt⟩ := valid
    cases ok : headers p len xs s with
    | err code v =>
      exact ⟨code,v,PlacementRefusal.fixedFailure h.wire h.low h.many fmt height ok⟩
    | ok _ t =>
      have fr := (fixed h).frame t ok
      have bad : PlacementAccess.outcome height.toNat xs.length (rows s p xs).ma b ≠ none :=
        fun yes => no b ⟨fmt,(fixed h).iff.mp ⟨_,ok⟩,(PlacementAccess.policy ..).mp yes⟩
      obtain ⟨code,fail⟩ := Option.ne_none_iff_exists'.mp bad
      exact ⟨code,t,PlacementAccess.refusal h.wire h.low h.many fmt ok
        (after (images h).ma fr).bytes (images h).maSize fail,fr.trace⟩
  · exact ⟨_,s,PlacementFormat.invalid h.wire h.low h.many (fun b fmt => valid ⟨b,fmt⟩) height,rfl⟩

theorem mode (fmt : Format (BankWire.message s p xs len) packed)
    (good : PlacementBankCheck.Rule e (rows s p xs)) (cap : xs.length ≤ 74)
    (wrong : byte (rows s p xs).ma 78 ≠ (if packed then 0 else 1)) :
    ∃ t, PlacementEntry.run p 1 s = .err 6006 t ∧ Frame s t 752 := by
  obtain ⟨t,ok⟩ := (fixed h).iff.mpr good
  have fr := (fixed h).frame t ok
  exact ⟨t,(PlacementRefusal.wrongMode h.wire h.low h.many fmt ok
    (after (images h).ma fr).bytes (images h).maSize cap wrong).1,fr⟩

end Program.PlacementBankEntry
