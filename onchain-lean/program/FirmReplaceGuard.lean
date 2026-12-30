import FirmReplaceRoute

namespace Program.FirmReplaceGuard
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open FirmReplaceRoute

theorem link (ho : Address.Stored s (name o) owner.account.key)
    (hb : Address.Stored s (name b) cap.account.key) (im : MakerHeader.Image s c book)
    (size : book.data.length = 1750) (t : SvmState) :
    links o b c s = .ok () t ↔
      (key book 10 = cap.account.key ∧ key book 42 = owner.account.key) ∧ t = s := by
  have lane : AccountImage.KeyAt s (data c+10) (key book 10) := AccountImage.asKey im.bytes 10 (by omega)
  have who : AccountImage.KeyAt s (data c+42) (key book 42) := AccountImage.asKey im.bytes 42 (by omega)
  simp [links,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    AccountImage.keyEq lane hb.bytes.data,and_assoc]
  intro _
  constructor
  · rintro ⟨rfl,h⟩;exact ⟨(AccountImage.keyEq who ho.bytes.data).mp h,rfl⟩
  · rintro ⟨h,rfl⟩;exact ⟨rfl,(AccountImage.keyEq who ho.bytes.data).mpr h⟩

theorem quiet (o a b c pid len count : Ptr) : BankTrace.Silent (prepare o a b c pid len count) := by
  have ver : BankTrace.Silent (FirmLookup.version c) := by
    unfold FirmLookup.version
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => BankTrace.require _ _
  have pub : BankTrace.Silent (FirmChange.publication c pid) := by
    rw [FirmLookup.parts]
    exact BankTrace.bind (MakerExitGuard.silentHeader _ _ _ _)
      (fun _ => BankTrace.bind (FirmLookup.silent _ _) (fun _ => ver))
  unfold prepare
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankTrace.bind (FirmPermitHeader.quiet _ _ _ _)
    (fun _ => FirmPermitHeader.quiet _ _ _ _))
  intro
  apply BankTrace.bind (FirmPermit.silent _ _ _ _)
  intro
  apply BankTrace.bind pub
  intro
  apply BankTrace.bind (BankTrace.bind (BankTrace.key _ _ _) (fun _ => BankTrace.key _ _ _))
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.require _ _

theorem markers (ok : prepare o a b c pid len count s = .ok () t) :
    count.toNat = 4 ∧ s.mem a = ABI.nonDupMarker ∧ s.mem b = ABI.nonDupMarker ∧
    FirmPublish.headers a b pid s = .ok () s ∧
    ∃ u, FirmPermit.identity o a b pid s = .ok () u ∧ u.mem c = ABI.nonDupMarker := by
  simp only [prepare,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,⟨_,rfl⟩,_,head,_,who,_,pub,_,_,_,_,rfl,_⟩ := ok
  obtain ⟨z,regOk,laneOk⟩ := who
  have paired := (bind_ok_iff ..).mp head
  obtain ⟨⟨⟩,_,first,second⟩ := paired
  obtain ⟨ma,rfl⟩ := FirmPermitHeader.marker first
  obtain ⟨mb,rfl⟩ := FirmPermitHeader.marker second
  rw [FirmLookup.parts,bind_ok_iff] at pub
  obtain ⟨⟨⟩,_,entry,_⟩ := pub
  rw [MakerExit.header,bind_ok_iff] at entry
  obtain ⟨⟨⟩,_,mark,_⟩ := entry
  exact ⟨rfl,ma,mb,head,_,(bind_ok_iff ..).mpr ⟨(),z,regOk,laneOk⟩,((requireNonDup_ok_iff ..).mp mark).1⟩

end Program.FirmReplaceGuard
