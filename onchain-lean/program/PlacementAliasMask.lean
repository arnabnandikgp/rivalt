import PlacementAliasSearch

namespace Program.PlacementAliasMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementSeekMask (Original AtKey)
open PlacementPackedCheck (step)
open PlacementPackedTrailer (rev answer)
open CollectSequence (bind)
open AccountImage (KeyAt)
variable {s t u v w z : SvmState} {p len height mask i q pid id clock : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {k : Key} {used : Nat}

open PlacementPackedDecision (scratch)
open PlacementPositionRule (address)
open PlacementPositionRoute (start)
open PlacementBankOrder (branch)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (fr : Frame s t 792) (room : 888 ≤ s.stackSp.toNat)
include h ready fr room

theorem legacy (ok : step s t p xs len = .ok mask v) :
    Original xs mask ∧ Frame s v (scratch (BankWire.message s p xs len)) := by
  by_cases create : rev (BankWire.message s p xs len) = 0
  · rw [scratch,ite_eq_left create]
    cases find : answer s t p xs len with
    | none =>
      obtain ⟨_,_,err⟩ := PlacementPackedCheck.missing h ready fr room create find
      rw [err] at ok
      cases ok
    | some pair =>
      obtain ⟨key,bump⟩ := pair
      obtain ⟨w,frame,target,op⟩ := PlacementPackedCheck.found h ready fr room create find
      rw [op] at ok
      obtain ⟨marked,rfl⟩ := PlacementAliasSearch.creation h.bank frame ready.1.1 target _
        ready.2.1.2.2.2.1 ok
      exact ⟨marked,frame⟩
  · rw [PlacementPackedCheck.replace h ready fr room create] at ok
    cases ok
    rw [scratch,ite_eq_right create]
    exact ⟨PlacementSeekMask.empty _,PlacementPackedCheck.first fr room⟩

theorem routed (ok : branch p len xs true clock t = .ok () u) :
    ∃ (mask : Ptr) (v : SvmState) (i : Ptr) (w : SvmState), Original xs (mask ||| (1 <<< i)) ∧
      AtKey s p xs (key (rows s p xs).exec 10) i ∧
      Frame s v (scratch (BankWire.message s p xs len)) ∧
      PlacementBankWitness.index p len xs v = .ok i v ∧
      address p len xs i v = .ok () w ∧ start s t p len clock xs mask i w = .ok () u := by
  obtain ⟨mask,v,op,next⟩ := (PlacementPackedEntry.split h ready fr clock).mp ok
  obtain ⟨marked,frame⟩ := legacy h ready fr room op
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have target := AccountImage.asKey (after im.exec frame).bytes 10 (by rw [im.execSize];decide)
  rw [PlacementPositionRoute.parts,bind_ok_iff] at next
  obtain ⟨i,a,search,later⟩ := next
  obtain ⟨hit,eq⟩ := PlacementAliasSearch.index h.bank frame ready.1.1 target search
  subst a
  have skip := PlacementSeekWindow.advance h.bank frame (n:=i) (i:=10) rfl (Nat.le_of_lt hit.1)
  rw [bind skip] at later
  change PlacementPositionRoute.resume s t p len clock xs mask i (PlacementChosen.cursor p xs i) v = .ok () u at later
  rw [PlacementPositionRoute.normalized,bind_ok_iff,OwnerContext.one] at later
  obtain ⟨w,addr,rest⟩ := later
  exact ⟨mask,v,i,w,PlacementSeekMask.add marked hit ready.2.1.2.2.2.1,hit,frame,search,addr,rest⟩

theorem position (ok : branch p len xs true clock t = .ok () u) :
    ∃ (mask : Ptr) (v : SvmState) (i : Ptr) (w : SvmState), Original xs (mask ||| (1 <<< i)) ∧
      AtKey s p xs (key (rows s p xs).exec 10) i ∧
      Frame s v (scratch (BankWire.message s p xs len)) ∧
      address p len xs i v = .ok () w ∧ start s t p len clock xs mask i w = .ok () u := by
  obtain ⟨mask,v,i,w,bits,hit,keep,_,path⟩ := routed h ready fr room ok
  exact ⟨mask,v,i,w,bits,hit,keep,path⟩

end Program.PlacementAliasMask
