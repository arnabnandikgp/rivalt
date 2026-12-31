import PlacementPositionPass

namespace Program.PlacementPagePass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementBankTail (Tail)
open PlacementBankWitness (index)
variable {ip : Raw} {i clock : Ptr}
open PlacementChosen (cursor Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedEntry (next)
variable {w z : SvmState} {gen : Ptr}

open PlacementPositionRoute (page start init request)
open PlacementBufferFrame (depth)
open AccountImage (KeyAt)

def answer (t w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  PlacementPageFind.answer w (buffer t) (OwnerPair.program p xs len)
    (keyPtr (accPtr p xs 7)) (keyPtr (cursor p xs i)) (dataPtr (accPtr p xs 9)+106)

def Service (t w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr)
    (e : Governance.Env) (ma ip order : Raw) :=
  answer t w p len xs i = e.derive (PackedRule.pageSeeds ma ip (byte order 106))

def proceed (s t : SvmState) (p len clock : Ptr) (xs : List SerializedAccSpec) (mask i : Ptr)
    (bump : UInt8) : SolanaM Unit := do
  let ctx ← init p len xs mask i
  request s t p len clock xs mask i ctx bump

theorem accepted {ma order : Raw} (fr : Frame t w used)
    (room : 80 ≤ w.stackSp.toNat) (space : 40 ≤ t.stackSp.toNat)
    (svc : Service t w p len xs i e ma ip order) :
    start s t p len clock xs mask i w = .ok () u ↔
      ∃ k b, e.derive (PackedRule.pageSeeds ma ip (byte order 106)) = some (k,b) ∧
        ∀ z, page p len xs (buffer t) i w = .ok b z →
          KeyAt z (buffer t) k ∧ z.readU8 (buffer t+32) = b ∧ Frame t z (used+80) ∧
          proceed s t p len clock xs mask i b z = .ok () u := by
  unfold Service at svc
  rw [← svc]
  have fit : (buffer t).toNat+33 ≤ t.stackSp.toNat := by
    have eq : (buffer t).toNat+40 = t.stackSp.toNat := (PlacementBranchStart.frame space).level
    omega
  change (page p len xs (buffer t) i >>= proceed s t p len clock xs mask i) w = _ ↔ _
  cases call : answer t w p len xs i with
  | none =>
    unfold answer at call
    obtain ⟨code,z,fail⟩ := PlacementPageFind.missing call
    unfold page
    rw [refused fail]
    simp
  | some pair =>
    obtain ⟨k,b⟩ := pair
    unfold answer at call
    obtain ⟨z,op,key,bump,keep⟩ := PlacementPageFind.returned fr room fit call
    unfold page
    rw [bind op]
    constructor
    · intro run
      refine ⟨k,b,rfl,?_⟩
      intro y pass
      rw [op] at pass
      cases pass
      exact ⟨key,bump,keep,run⟩
    · rintro ⟨_,_,eq,rest⟩
      cases eq
      exact (rest z op).2.2.2

end Program.PlacementPagePass
