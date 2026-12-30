import MakerExitBound

namespace Program.MakerExitGuard
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitHeader MakerExitLookup MakerExitRoute

theorem silentHeader (a pid size disc : Ptr) : BankTrace.Silent (MakerExit.header a pid size disc) := by
  unfold MakerExit.header
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem silentReg (o a b pid : Ptr) : BankTrace.Silent (MakerExit.registration o a b pid) := by
  rw [regParts]
  apply BankTrace.bind (silentHeader _ _ _ _)
  intro
  apply BankTrace.bind (regSilent _ _)
  intro
  unfold checkReg
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem silentMargin (o a b pid : Ptr) : BankTrace.Silent (MakerExit.margin o a b pid) := by
  rw [marginParts]
  apply BankTrace.bind (silentHeader _ _ _ _)
  intro
  apply BankTrace.bind (marginSilent _ _ _ _)
  intro
  unfold checkMargin
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem quiet (o a b pid count : Ptr) : BankTrace.Silent (prepare o a b pid count) := by
  unfold prepare
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (silentReg _ _ _ _)
  intro
  apply BankTrace.bind (silentMargin _ _ _ _)
  exact fun _ => BankTrace.require _ _

theorem markers (ok : prepare o a b pid count s = .ok () t) :
    count.toNat = 3 ∧ s.mem a = ABI.nonDupMarker ∧ s.mem b = ABI.nonDupMarker := by
  simp only [prepare,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireNonDup_ok_iff,
    require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨bm,rfl⟩,_,one,_,_,rfl,_⟩ := ok
  rw [regParts,bind_ok_iff] at one
  obtain ⟨⟨⟩,_,head,_⟩ := one
  rw [MakerExit.header,bind_ok_iff] at head
  obtain ⟨⟨⟩,_,marker,_⟩ := head
  exact ⟨rfl,((requireNonDup_ok_iff ..).mp marker).1,bm⟩

end Program.MakerExitGuard
