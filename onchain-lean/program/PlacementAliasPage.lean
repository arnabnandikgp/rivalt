import PlacementAliasSlot

namespace Program.PlacementAliasPage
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

open PlacementChosen (cursor)
open PlacementBankWitness (index)
open PlacementTickPass (position)
open PlacementPositionRule (address)
open PlacementPositionRoute (start request page)
open PlacementPackedDecision (scratch)
open PlacementBranchStart (buffer)
open PlacementBankOrder (branch)
open PlacementContext (base state)
open BankTable (descriptor record)
open CollectTable (input)
variable {ip : Raw} {b : UInt8} {ctx : Ptr} {a y : SvmState} {m n : Nat}

open PlacementAliasSlot (Passive Selected)
open PlacementContext (Pointers)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementRequestRoute (prepare check post)
variable {rt : StartRule.Runtime} {prior : Ptr}

structure Window (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (n : Nat) : Prop where
  frame : Frame s t n
  lo : t.stackSp.toNat ≤ ctx.toNat
  hi : ctx.toNat+424 ≤ s.stackSp.toNat
  countAt : t.readU64 (ctx+24) = count xs
  first : t.readU64 (ctx+152) = accPtr p xs 10
  marked : Original xs (t.readU64 (ctx+32))

structure Enter (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (ctx i : Ptr) (ip : Raw) (b : UInt8) : Prop where
  selected : Selected s p xs i ip
  window : ∃ n, n ≤ 1504 ∧ Window s u p len xs ctx n
  key : ∃ k, KeyAt u (buffer (stamp t)) k ∧ u.readU8 (buffer (stamp t)+32) = b

theorem init (fr : Frame s z n) (space : 424 ≤ z.stackSp.toNat)
    (marked : Original xs (mask ||| (1 <<< i))) :
    Window s (state z p len xs mask i) p len xs (base z) (n+424) := by
  obtain ⟨a,afterInit⟩ := PlacementContext.setup (OwnerPair.program p xs len) (accPtr p xs 10)
    (count xs) (mask ||| (1 <<< i)) space
  have eq : (base z).toNat+424 = z.stackSp.toNat := afterInit.level
  have top := fr.level
  refine ⟨compose fr afterInit,Nat.le_refl _,by omega,a.count,a.start,?_⟩
  rw [state,a.used]
  exact marked

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (pass : Passive xs)
include h ready pass

theorem entered (rd : Read s t e) (room : 1504 ≤ s.stackSp.toNat)
    (run : branch p len xs true (ptr t) (stamp t) = .ok () u) :
    ∃ mask i ip ctx b a, Enter s t a p len xs ctx i ip b ∧
      request s (stamp t) p len (ptr t) xs mask i ctx b a = .ok () u := by
  obtain ⟨mask,v,i,w,marked,_,fr,idx,addr,op⟩ :=
    PlacementAliasMask.routed h ready rd.frame (by omega) run
  have sel := PlacementAliasSlot.selected h ready pass fr idx
  have cap : scratch (BankWire.message s p xs len) ≤ 888 := by unfold scratch;split <;> decide
  have min : 832 ≤ scratch (BankWire.message s p xs len) := by unfold scratch;split <;> decide
  have lev := fr.level
  have afterAddr := PlacementAliasSlot.addressFrame h sel fr (by omega) addr
  have before := compose fr afterAddr
  have level := before.level
  have head := rd.frame.level
  have fit : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat :=
    (PlacementBranchStart.frame (by omega : 40 ≤ (stamp t).stackSp.toNat)).level
  rw [start,bind_ok_iff] at op
  obtain ⟨b,z,find,done⟩ := op
  unfold page at find
  cases eq : PlacementPagePass.answer (stamp t) w p len xs i with
  | none =>
    unfold PlacementPagePass.answer at eq
    obtain ⟨_,_,fail⟩ := PlacementPageFind.missing eq
    rw [fail] at find
    cases find
  | some pair =>
    obtain ⟨key,bump⟩ := pair
    unfold PlacementPagePass.answer at eq
    obtain ⟨y,found,target,byteAt,afterPage⟩ :=
      PlacementPageFind.returned before (by omega) (by omega) eq
    rw [found] at find
    cases find
    have depth := afterPage.level
    have space : 424 ≤ z.stackSp.toNat := by omega
    have later := (PlacementContext.setup (OwnerPair.program p xs len) (accPtr p xs 10)
      (count xs) (mask ||| (1 <<< i)) space).2
    have result := PlacementContextData.preserve later (by omega)
      (by have := s.stackSp.toNat_lt;omega) target byteAt
    rw [bind (PlacementContext.allocated z p len xs mask i)] at done
    exact ⟨mask,i,_,_,_,_,⟨sel,⟨_,by omega,init afterPage space marked⟩,key,result⟩,done⟩

end Program.PlacementAliasPage
