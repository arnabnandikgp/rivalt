import FirmPermitHeader

namespace Program.FirmPermitIdentity
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitLookup FirmLaneLookup

def check (left right off last : Ptr) : SolanaM Unit := do
  requireKeyEq (data right+off) (name left) 2001
  SolanaM.require ((← loadU8 (data right) 8) == 7 && (← loadU8 (data right) last) == 1) 6014

theorem regParts :
    FirmPublish.registration o a pid = (do
      regKey a pid
      check o a 46 214 : SolanaM Unit) := by
  simp only [regKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem laneParts :
    FirmPublish.lane a b pid = (do
      checkKeyOf a b pid
      check a b 10 190 : SolanaM Unit) := by
  simp only [checkKeyOf,MakerAddress.verify,GovernRole.assoc]
  rfl

def Linked (x y : Raw) (off last : Nat) :=
  key y off = x.account.key ∧ byte y 8 = 7 ∧ byte y last = 1

theorem linked {off last : Ptr} (ho : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (start : off.toNat+32 ≤ reg.data.length)
    (verAt : 8 < reg.data.length) (endAt : last.toNat < reg.data.length) (t : SvmState) :
    check o a off last s = .ok () t ↔ Linked owner reg off.toNat last.toNat ∧ t = s := by
  have own : AccountImage.KeyAt s (data a+off) (key reg off.toNat) := by
    simpa using AccountImage.asKey ha.bytes off.toNat start
  have ver : s.mem (data a+8) = byte reg 8 := AccountImage.asByte ha.bytes 8 verAt
  have active : s.mem (data a+last) = byte reg last.toNat := by
    simpa using AccountImage.asByte ha.bytes last.toNat endAt
  simp [Linked,check,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq own ho.bytes.data,ver,active,and_assoc]

theorem quiet (o a off last : Ptr) : BankTrace.Silent (check o a off last) := by
  unfold check
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem registration (o a pid : Ptr) : BankTrace.Silent (FirmPublish.registration o a pid) := by
  rw [regParts]
  exact BankTrace.bind (regSilent _ _) (fun _ => quiet _ _ _ _)

theorem lane (a b pid : Ptr) : BankTrace.Silent (FirmPublish.lane a b pid) := by
  rw [laneParts]
  exact BankTrace.bind (silent _ _ _) (fun _ => quiet _ _ _ _)

end Program.FirmPermitIdentity
