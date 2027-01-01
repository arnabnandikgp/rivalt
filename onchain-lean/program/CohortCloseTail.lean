import CohortClosePrepare

namespace Program.CohortCloseTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}
open CohortCloseView (View)
open CohortCloseMarkers (Images)
open CohortCloseCreateRule (Permit Written issue)
open CohortCloseReceiverKeys (Keyed)
open CohortCloseSpace (Space)
open GovernInput (Frame)
open Governance (field)
variable {rb gb : UInt8}

open StartInput (Input)
open BankTable (descriptor)
open AccountView (nextCursor)
open CohortClosePrepare (Prepared)
variable {i : Nat}

theorem untouched (sp : Space q b) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (a : Prepared s t q rt msg b rb gb) (j : Ptr) (lo : q.first.toNat ≤ j.toNat) :
    t.mem j = s.mem j := by
  obtain ⟨v,opened,finish⟩ := a.ready
  obtain ⟨u,_,first,_,paid⟩ := opened.paid
  have right := Nat.le_trans sp.next lo
  have enough : s.stackSp.toNat ≤ j.toNat := by
    have := sp.posts.progress.low
    change ACC_MEM_LO.toNat ≤ q.g.toNat at this
    omega
  have start : u.stackSp.toNat ≤ j.toNat := by have := first.level;omega
  rw [finish.keep _ (Nat.le_trans paid.stack start),
    paid.frame _ start (CohortClosePreserve.beyond sp right),first.keep _ enough]

structure Tail (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  keep : ∀ j : Ptr, (accPtr p xs 23).toNat ≤ j.toNat → t.mem j = s.mem j
  low : t.stackSp.toNat ≤ ACC_MEM_LO.toNat

theorem preserved (sp : Space (slots p len xs) b) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (a : Prepared s t (slots p len xs) rt msg b rb gb) : Tail s t p xs := by
  have stable := untouched sp low a
  obtain ⟨v,opened,finish⟩ := a.ready
  obtain ⟨u,_,first,_,paid⟩ := opened.paid
  refine ⟨stable,?_⟩
  have := paid.stack
  have := first.level
  have := finish.level
  omega

variable (h : Input s p len xs rt (b.list tail)) (z : Tail s t p xs)
include h z

theorem marker (lo : 23 ≤ i) (hi : i < xs.length) :
    t.readU8 (accPtr p xs i) = ABI.nonDupMarker ↔ (descriptor xs i).isDup = false := by
  have eq := z.keep _ (BankFundSpace.monotone h.bank lo (Nat.le_of_lt hi))
  change t.mem _ = _ ↔ _
  rw [eq]
  constructor
  · exact BankDescriptor.original h.bank hi (BankObserved.initial s)
  · intro orig
    have ok := BankDescriptor.valid h.bank hi
    rw [ValidAccSlot,ite_eq_right (by simp [orig])] at ok
    exact ok.1

theorem next (lo : 23 ≤ i) (hi : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    nextCursor (accPtr p xs i) t = .ok (accPtr p xs (i+1)) t := by
  have original := h.bank.wire.nextCursor_at (k:=i) hi
  have eq := z.keep _ (BankFundSpace.monotone h.bank lo (Nat.le_of_lt hi))
  have sz := (BankFundSpace.slot h.bank hi orig).pad
  have limit := (accPtr p xs (i+1)).toNat_lt
  have image : BankFrame.same s t (accPtr p xs i) 88 := fun j left _ =>
    z.keep j (Nat.le_trans (BankFundSpace.monotone h.bank lo (Nat.le_of_lt hi)) left)
  have length : t.readU64 (accPtr p xs i+ABI.accDataLenOffset) =
      s.readU64 (accPtr p xs i+ABI.accDataLenOffset) := BankFrame.word image (by omega) 80 (by decide)
  have yes : s.mem (accPtr p xs i) = ABI.nonDupMarker := eq.symm.trans ((marker h z lo hi).mpr orig)
  simp only [nextCursor,rawLoadU8,rawLoadU64,SvmState.readU8,Bind.bind,SolanaM.bind,
    eq,yes,BEq.rfl,ite_true,length,Pure.pure,SolanaM.pure] at original ⊢
  rw [(SvmStep.ok.inj original).1]

end Program.CohortCloseTail
