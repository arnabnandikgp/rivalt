import WideScan

namespace Program.WideDivide
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory WideOperation WideStep

def ready (a b d : Ptr) : SolanaM Unit := do
  Owner.check (!(← Wide.zero d) && !(← Wide.less d a) && (← loadU64 d 8) < 0x4000000000000000)
  Owner.check ((← loadU64 b 8) < 256)

def Allowed (s : SvmState) (a b d : Ptr) :=
  0 < value s d ∧ value s a ≤ value s d ∧ value s d < 2^126 ∧ value s b < 2^72

def init (q r : Ptr) : SolanaM Unit := do
  Wide.set q 0 0
  Wide.set r 0 0

def finish (q r : Ptr) (negative : Bool) : SolanaM Unit := do
  if negative then
    Wide.negate q q
    Wide.negate r r

theorem parts (q r a b d : Ptr) (negative : Bool) :
    Wide.divide q r a b d negative = (do
      ready a b d
      init q r
      WideScan.scan q r a b d 9
      finish q r negative) := by
  simp only [ready,init,WideScan.scan,finish,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

variable {s t : SvmState} {q r a b d : Ptr}

theorem high (s : SvmState) (b d : Ptr) :
    (s.readU64 (d+8) < 0x4000000000000000 ↔ value s d < 2^126) ∧
    (s.readU64 (b+8) < 256 ↔ value s b < 2^72) := by
  have ld := (s.readU64 d).toNat_lt
  have lb := (s.readU64 b).toNat_lt
  simp only [value,WideValue.join,UInt64.lt_iff_toNat_lt,
    show (0x4000000000000000:UInt64).toNat = 2^62 by rfl,show (256:UInt64).toNat = 256 by rfl]
  omega

theorem guard (s t : SvmState) (a b d : Ptr) :
    ready a b d s = .ok () t ↔ Allowed s a b d ∧ t = s := by
  have limits := high s b d
  simp only [ready,bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,
    WideOperation.zero,WideOperation.less,SvmStep.ok.injEq,loadU64,rawLoadU64]
  simp [Allowed,limits.1,limits.2,and_assoc]
  grind

theorem start (h : WideScan.Layout q r a b d) (adm : Allowed s a b d) :
    ∃ t, init q r s = .ok () t ∧ Frame s t q r ∧ Prefix t q r a d 0 := by
  obtain ⟨u,op,out⟩ := WideOperation.set s h.fq 0 0
  obtain ⟨t,last,rem⟩ := WideOperation.set u h.fr 0 0
  have fr : Frame s t q r :=
    ⟨fun x i j => (rem.keep x j).trans (out.keep x i),rem.level.trans out.level,
      rem.quiet.trans out.quiet⟩
  refine ⟨t,(bind_ok_iff ..).mpr ⟨(),_,op,last⟩,fr,?_⟩
  rw [Prefix,rem.other h.fq (Or.symm h.qr),out.eq,rem.eq,fr.other h.fd h.qd h.rd,
    fr.other h.fa h.qa h.ra,show WideValue.join 0 0 = 0 by rfl,Nat.zero_mul,Nat.zero_mul,Nat.add_zero]
  exact ⟨rfl,adm.1,adm.2.1,adm.2.2.1⟩

def applySign (negative : Bool) (n : Nat) := if negative then (2^128-n) % 2^128 else n

theorem signed (s : SvmState) (h : WideScan.Layout q r a b d) (negative : Bool) :
    ∃ t, finish q r negative s = .ok () t ∧ Frame s t q r ∧
      value t q = applySign negative (value s q) ∧ value t r = applySign negative (value s r) := by
  cases negative
  · exact ⟨s,rfl,⟨fun _ _ _ => rfl,rfl,rfl⟩,rfl,rfl⟩
  · obtain ⟨u,op,out⟩ := WideOperation.negate s h.fq q
    obtain ⟨t,last,rem⟩ := WideOperation.negate u h.fr r
    refine ⟨t,?_,⟨fun x i j => (rem.keep x j).trans (out.keep x i),rem.level.trans out.level,
      rem.quiet.trans out.quiet⟩,?_,?_⟩
    · simp only [finish,ite_true,Bind.bind,SolanaM.bind,op,last]
    · rw [rem.other h.fq (Or.symm h.qr),out.eq];rfl
    · rw [rem.eq,out.other h.fr h.qr];rfl

def Input (s : SvmState) (a b d : Ptr) (negative : Bool) :=
  Epoch.divide (if negative then -(↑(value s b*value s a) : Int) else ↑(value s b*value s a)) (value s d)

def pack (x : Int) := (x % 2^128).toNat

theorem packed (negative : Bool) (v : Nat) (small : v < 2^128) :
    pack (if negative then -(v : Int) else v) = applySign negative v := by
  cases negative <;> simp only [pack,applySign,Bool.false_eq_true,ite_true,ite_false] <;> omega

theorem complete (h : WideScan.Layout q r a b d) (adm : Allowed s a b d) (negative : Bool) :
    let expected := Input s a b d negative
    ∃ t, Wide.divide q r a b d negative s = .ok () t ∧ Frame s t q r ∧
      value t q = pack expected.ticks ∧ value t r = pack expected.remainder := by
  obtain ⟨u,setup,f,pre⟩ := start h adm
  have fit : value u b < 2^72 := by rw [f.other h.fb h.qb h.rb];exact adm.2.2.2
  obtain ⟨v,body,g,quo,rem⟩ := WideScan.nine h fit pre
  rw [f.other h.fa h.qa h.ra,f.other h.fb h.qb h.rb,f.other h.fd h.qd h.rd] at quo rem
  obtain ⟨post,last,done,qout,rout⟩ := signed v h negative
  have eq := WideProof.signed _ _ _ adm.1 adm.2.1 adm.2.2.2 negative
  rw [WideProof.scanExact _ _ adm.1 adm.2.1 _ _ adm.2.2.2] at eq
  dsimp only at eq
  rw [← quo,← rem] at eq
  dsimp only [Input]
  rw [eq]
  refine ⟨post,?_,(f.thenFrame g).thenFrame done,?_,?_⟩
  · rw [parts]
    exact (bind_ok_iff ..).mpr ⟨(),_,(guard ..).mpr ⟨adm,rfl⟩,
      (bind_ok_iff ..).mpr ⟨(),_,setup,(bind_ok_iff ..).mpr ⟨(),_,body,last⟩⟩⟩
  · exact qout.trans (packed negative _ (size v q)).symm
  · exact rout.trans (packed negative _ (size v r)).symm

theorem accepted (h : WideScan.Layout q r a b d) (s : SvmState) (negative : Bool) :
    (∃ t, Wide.divide q r a b d negative s = .ok () t) ↔ Allowed s a b d := by
  constructor
  · rintro ⟨t,op⟩
    rw [parts,bind_ok_iff,OwnerContext.one] at op
    obtain ⟨u,first,_⟩ := op
    exact ((guard ..).mp first).1
  · intro adm
    obtain ⟨t,op,_⟩ := complete h adm negative
    exact ⟨t,op⟩

end Program.WideDivide
