import FirmLookup

namespace Program.FirmGate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmLookup

def Checked (e : Env) (book : Raw) := MakerExitHeader.Valid book e.clearing 1750 0x682b5532f0d36bfc ∧
  e.address (seeds book) = some book.account.key ∧ byte book 8 = 7

theorem check (h : MakerHeader.Image s a book) (id : Address.Stored s pid e.clearing)
    (w : s.readU8 (a+ABI.accIsWritableOffset) ≠ 0 ↔ book.account.writable = true)
    (room : 88 ≤ s.stackSp.toNat)
    (svc : book.data.length = 1750 → result s a pid = e.address (seeds book)) :
    Spec s (FirmChange.publication a pid s) 88 (Checked e book) := by
  rw [parts]
  apply MakerBound.guarded (MakerExitHeader.header h id w (by decide))
  intro good
  have size : book.data.length = 1750 := good.2.2.1
  have step := lookup (pid := pid) h.info.address room
  rw [svc size] at step
  exact combine step (fun _ _ fr => asSpec (supported (MakerHeader.later h fr) size))

theorem checked : authorized e actor book = true ↔ actor.signer = true ∧ Checked e book := by
  simp only [FirmRule.authorized,Checked,MakerExitHeader.Valid,Bool.and_eq_true,beq_iff_eq,and_assoc]
  rfl

theorem quiet (o a pid len count : Ptr) (move : Bool) :
    BankTrace.Silent (FirmChange.prepare o a pid len count move) := by
  have ver : BankTrace.Silent (version a) := by
    unfold FirmLookup.version
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => BankTrace.require _ _
  have head : BankTrace.Silent (FirmChange.publication a pid) := by
    rw [parts]
    exact BankTrace.bind (MakerExitGuard.silentHeader _ _ _ _)
      (fun _ => BankTrace.bind (silent _ _) (fun _ => ver))
  unfold FirmChange.prepare
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind head
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.require _ _

theorem marker (ok : FirmChange.prepare o a pid len count move s = .ok () t) :
    count.toNat = 2 ∧ s.mem a = ABI.nonDupMarker := by
  simp only [FirmChange.prepare,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,⟨_,rfl⟩,_,one,_,_,rfl,_⟩ := ok
  rw [parts,bind_ok_iff] at one
  obtain ⟨⟨⟩,_,head,_⟩ := one
  rw [MakerExit.header,bind_ok_iff] at head
  obtain ⟨⟨⟩,_,mark,_⟩ := head
  exact ⟨rfl,((requireNonDup_ok_iff ..).mp mark).1⟩

end Program.FirmGate
