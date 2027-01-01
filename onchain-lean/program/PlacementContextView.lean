import PlacementContext

namespace Program.PlacementContextView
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

open PlacementContext (Pointers staged base state)
open PlacementPackedCheck (Allowed)
open CollectMask (Tracked)
open MakerClock (ptr stamp)
open AccountImage (KeyAt)

def Known (extra : List Raw) (prior : List Key) :=
  ∀ k ∈ prior, ∃ a ∈ extra, a.account.key = k

theorem witness {ma : Raw} {msg : Bytes} {extra : List Raw}
    (allow : Allowed e ma msg extra mask) :
    ∃ prior, Tracked mask extra prior ∧ Known extra prior := by
  unfold Allowed at allow
  split at allow
  · obtain ⟨k,b,_,_,⟨x,hit,_⟩,tr⟩ := allow
    refine ⟨[k],tr,?_⟩
    intro j member
    obtain rfl := List.mem_singleton.mp member
    exact ⟨x,RiskWire.lookup_bound hit⟩
  · subst mask
    exact ⟨[],CollectTracked.empty _,by simp [Known]⟩

theorem view (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (fr : Frame s z used) (room : 424 ≤ z.stackSp.toNat) (chosen : Chosen s p xs e i ip)
    (allow : Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask) :
    let a := state z p len xs mask i
    let ctx := base z
    Frame s a (used+424) ∧ ctx.toNat+424 = z.stackSp.toNat ∧
      Pointers a ctx (OwnerPair.program p xs len) (accPtr p xs 10) (count xs) (mask ||| (1 <<< i)) ∧
      ∃ prior, Tracked mask (rest s p xs) prior ∧ Known (rest s p xs) prior ∧
        CollectView.View a ctx (rest s p xs) (key (rows s p xs).exec 10 :: prior) := by
  obtain ⟨ptrs,keep⟩ := PlacementContext.setup (OwnerPair.program p xs len)
    (accPtr p xs 10) (count xs) (mask ||| (1 <<< i)) room
  have bound : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have cap := fr.level
  have level : (base z).toNat+424 = z.stackSp.toNat := keep.level
  obtain ⟨prior,tr,known⟩ := witness allow
  refine ⟨compose fr keep,level,ptrs,prior,tr,known,?_⟩
  unfold state
  refine ⟨Nat.le_of_eq (congrArg UInt64.toNat ptrs.stack),by omega,?_,?_,
    PlacementBankTail.limit ready,PlacementBankTail.unique ready tail,?_,?_⟩
  · rw [ptrs.start]
    exact PlacementBankTail.table ready tail h (compose fr keep)
  · rw [ptrs.count]
    exact PlacementBankTail.size ready h
  · rw [ptrs.used]
    exact PlacementChosen.mark ready tail chosen tr
  · intro k member
    rcases List.mem_cons.mp member with rfl|old
    · exact ⟨ip,RiskWire.lookup_bound chosen.1⟩
    · exact known k old

end Program.PlacementContextView
