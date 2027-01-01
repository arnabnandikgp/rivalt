import CancelDispatchResult

namespace Program.CancelDispatchTail
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open GovernInput (Frame)
open CancelShape (Format)
open CancelDispatch (request run)
open CollectSequence (bind refused)
open MakerRoute (num countEq)
variable {s t u : SvmState} {p len height code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool}

open CancelDispatchRoute (few enough route body)
open CancelDispatchResult (Ready checked)

/-! Proof-only composition. The compiled front end has no higher-order
parameters. An inlined destination branch may use all parsed addresses
and the first remaining cursor without reparsing after validation. -/
abbrev Next := Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Bool → SolanaM Unit

def direct (input height : Ptr) (next : Next) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 7) Err.notEnoughAccountKeys
  let (actor,domain,market,layout,ma,rec,order,ix,pid) ← Input.parse7 input
  let first ← AccountView.nextCursor order
  let packed ← request actor domain market layout ma rec order ix.ptr ix.len pid count height
  next actor domain market layout ma rec order first ix.ptr ix.len pid count packed

def branch (p len : Ptr) (xs : List SerializedAccSpec) (next : Next) (packed : Bool) :=
  next (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
    (accPtr p xs 5) (accPtr p xs 6) (accPtr p xs 7) (OwnerPair.message p xs) len
    (OwnerPair.program p xs len) (UInt64.ofNat xs.length) packed

variable {next : Next}

theorem linked (wire : ValidSerializedInput s p xs len) (height : Ptr) (next : Next) :
    direct p height next s = (run p height >>= branch p len xs next) s := by
  by_cases many : 7 ≤ xs.length
  · rw [direct,bind (num wire),bind (enough wire many),bind (wire.parse7_valid many)]
    dsimp only
    rw [bind (wire.nextCursor_at (k:=6) many)]
    have replace : (run p height >>= branch p len xs next) s =
        (body p len height xs >>= branch p len xs next) s := by
      simp only [Bind.bind,SolanaM.bind,route wire many]
    rw [replace]
    rfl
  · have no : ¬ (UInt64.ofNat xs.length ≥ 7) := by
      rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
      exact many
    rw [direct,bind (num wire),decide_eq_false no,refused (few wire (Nat.lt_of_not_ge many) height)]
    rfl

theorem declined (wire : ValidSerializedInput s p xs len) (next : Next)
    (bad : run p height s = .err code t) :
    direct p height next s = .err code t := by
  rw [linked wire,refused bad]

theorem accepted (h : CancelGateRaw.Runtime s p xs len e) :
    direct p height next s = .ok () u ↔
      ∃ b, Ready s p xs len height e b ∧
        ∀ t, run p height s = .ok b t → Frame s t 464 ∧ branch p len xs next b t = .ok () u := by
  rw [linked h.bank.wire,bind_ok_iff]
  constructor
  · rintro ⟨b,t,ok,finish⟩
    have spec := checked h height b
    refine ⟨b,spec.iff.mp ⟨t,ok⟩,?_⟩
    intro v op
    rw [ok] at op
    cases op
    exact ⟨spec.frame t ok,finish⟩
  · rintro ⟨b,ready,finish⟩
    obtain ⟨t,ok⟩ := (checked h height b).iff.mpr ready
    exact ⟨b,t,ok,(finish t ok).2⟩

end Program.CancelDispatchTail
