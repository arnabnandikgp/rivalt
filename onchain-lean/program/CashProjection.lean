import CashDecoded

namespace Program.CashProjection
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded

/-! The host asks for distinct token keys. The program checks the
initialized byte on each record. State both restrictions explicitly for
the ordinary SPL profile. Signatures and relationships remain outcomes. -/
structure Ordinary (y : Rows) : Prop where
  distinct : y.w.account.key ≠ y.v.account.key
  wallet : byte y.w 108 = 1
  vault : byte y.v 108 = 1
  ledger : y.l.executable = false

theorem allowed {y : Rows} (r : Runtime) (h : Ordinary y) :
    Allowed r y ↔ Records y ∧ CashAccounts.check r (context y) = true := by
  have tag : encode 8 (0x9b8205a5585c3a7f:Ptr).toNat =
      [127,58,92,88,165,5,130,155] := by decide
  simp only [Allowed,Records,CashPrincipal.Domain,OwnerContract.Active,CashLedgerGate.Ledger,
    Header,CashPrincipal.env,CashToken.Classic,Tokens,CashToken.Token,CashVaultGate.Allowed,
    CashVaultGate.Keys,CashAccounts.check,context,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,
    tag,h.ledger,h.wallet,h.vault,show (76:Ptr).toNat = 76 by rfl]
  have ne := h.distinct
  constructor <;> intro ok <;> grind

theorem authorized {y : Rows} (r : Runtime) (h : Ordinary y) :
    Allowed r y ↔ Records y ∧ CashAccounts.authorized r (context y) := by
  rw [allowed r h,CashAccounts.check_iff]

theorem admission {s : SvmState} {p : Slots} {y : Rows} {r : Runtime}
    (im : Images s p r y) (adr : Responses s p r y) (room : 424 ≤ s.stackSp.toNat)
    (h : Ordinary y) :
    Spec s (inspect p s) 424 (Records y ∧ CashAccounts.authorized r (context y)) :=
  GovernCheck.change (CashAdmission.checked im adr room) (authorized r h)

theorem funds {s : SvmState} {p : Slots} {y : Rows} {r : Runtime}
    (im : Images s p r y) (sep : (AccountView.dataPtr p.m).toNat+1698 ≤ (AccountView.dataPtr p.l).toNat) :
    CashStore.Images s (AccountView.dataPtr p.m) (AccountView.dataPtr p.l) y.m y.l (balances y) :=
  ⟨im.m.bytes,im.l.bytes,im.ms,im.ls,sep,rfl,rfl,rfl,rfl,rfl,rfl⟩

theorem readback {k : Nat} {s t : SvmState} {p : Slots} {y : Rows} {r : Runtime}
    (im : Images s p r y) (sep : (AccountView.dataPtr p.m).toNat+1698 ≤ (AccountView.dataPtr p.l).toNat)
    (fr : Frame s t k) :
    CashProof.balances t (AccountView.dataPtr p.m) (AccountView.dataPtr p.l)
      (AccountView.dataPtr p.v) = (balances y).funds := by
  have h : CashStore.Images t (AccountView.dataPtr p.m) (AccountView.dataPtr p.l) y.m y.l (balances y) :=
    ⟨(after im.m fr).bytes,(after im.l fr).bytes,im.ms,im.ls,sep,rfl,rfl,rfl,rfl,rfl,rfl⟩
  exact h.balances (OwnerRead.wordAt (after im.v fr).bytes 64 (by rw [im.vs];decide))

end Program.CashProjection
