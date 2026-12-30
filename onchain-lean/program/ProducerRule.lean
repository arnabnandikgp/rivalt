import ProducerCode
import CreateDomainToken
import MakerHeader
import RegisterShard

namespace Program.ProducerRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
/- The byte order of Key follows the account wire convention. These are MAKER_A,
MAKER_B and the upgradeable loader in clearing/src/makers.rs. -/
abbrev first : Key := 0xf96761022de3f3b33107511c1894a784107f87bf6b88b1bf0ca896419b1190f3
abbrev second : Key := 0x35b8cd5503320b5b2b10f1c9be5a65f3cd28f5f77dd8275df529812e61496cf9
abbrev upgradeable : Key := 0x00008004107a53c0d224c1163db9c2002bae63f73e1510e2b0a1884e91f6a802

def identities (a b : Raw) :=
  (a.account.key == first || a.account.key == second) && a.executable &&
  a.account.program == upgradeable && b.account.program == upgradeable && !b.executable

def linked (a b : Raw) :=
  a.data.length == 36 && Wire.read a.data 0 4 == 2 && key a 4 == b.account.key &&
  45 < b.data.length && b.data.length ≤ 1048576 && Wire.read b.data 0 4 == 3

def check (a b : Raw) (expected : Key) : Option Ptr :=
  if identities a b && linked a b then
    if Sha256.hash b.data == Governance.asBytes expected then none else some 6015
  else some 6014

theorem decision (a b : Raw) (expected : Key) :
    check a b expected = none ↔
    (a.account.key = first ∨ a.account.key = second) ∧ a.executable = true ∧
    a.account.program = upgradeable ∧ b.account.program = upgradeable ∧ b.executable = false ∧
    a.data.length = 36 ∧ Wire.read a.data 0 4 = 2 ∧ key a 4 = b.account.key ∧
    45 < b.data.length ∧ b.data.length ≤ 1048576 ∧ Wire.read b.data 0 4 = 3 ∧
    Sha256.hash b.data = Governance.asBytes expected := by
  have accept : check a b expected = none ↔
      (identities a b && linked a b) = true ∧ Sha256.hash b.data = Governance.asBytes expected := by
    unfold check
    split <;> simp_all
  rw [accept]
  simp [identities,linked,and_assoc]

structure View (s : SvmState) (p : Ptr) (a : Raw) : Prop extends MakerHeader.Image s p a where
  executable : s.readU8 (p+ABI.accIsExecutableOffset) ≠ 0 ↔ a.executable = true

variable {s : SvmState} {p d : Ptr} {a b : Raw}
open AccountImage

theorem same (s : SvmState) (p : Ptr) (v : Pubkey) :
    ProducerCode.same p v.w0 v.w1 v.w2 v.w3 s =
      .ok (decide (readPubkey s p = v)) s := by
  simp only [ProducerCode.same,Bind.bind,SolanaM.bind,Pure.pure,SolanaM.pure,loadU64,rawLoadU64,
    UInt64.add_zero,SvmStep.ok.injEq,and_true]
  apply Bool.eq_iff_iff.mpr
  cases v
  simp [readPubkey,and_assoc]

theorem literal {k : Key} (im : KeyAt s p k) (v : Pubkey) (x : Key)
    (repr : pub v = encode 32 x.toNat) :
    ProducerCode.same p v.w0 v.w1 v.w2 v.w3 s = .ok (k == x) s := by
  rw [same]
  apply congrArg (fun b => SvmStep.ok b s)
  apply Bool.eq_iff_iff.mpr
  simp only [decide_eq_true_eq,beq_iff_eq,CreateFresh.literal im v x repr]

end Program.ProducerRule
