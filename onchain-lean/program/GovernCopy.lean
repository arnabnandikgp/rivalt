import GovernProof
import LeanSVM.Verify.Cpi
import LeanSVM.Verify.MemBytes

namespace Program.GovernCopy
open LeanSVM LeanSVM.Verify Venue Venue.CashWire Program.GovernProof

structure Layout (m st ix : Ptr) : Prop where
  src : (ix+16).toNat + 36 ≤ 2^64
  dst : (m+47).toNat + 36 ≤ 2^64
  rev : (st+42).toNat + 8 ≤ 2^64
  apart : (ix+16).toNat + 36 ≤ (m+47).toNat ∨ (m+47).toNat + 36 ≤ (ix+16).toNat
  keep : (m+47).toNat + 36 ≤ (st+42).toNat ∨ (st+42).toNat + 8 ≤ (m+47).toNat

def copied (s : SvmState) (m ix : Ptr) : SvmState :=
  {s with mem := memCopyBytes s.mem (m+47) (ix+16) 36}

theorem copyStep (s : SvmState) (m st ix : Ptr) (h : Layout m st ix) :
    memcpy (m+47) (ix+16) 36 s = .ok () (copied s m ix) := by
  have apart := h.apart.symm
  have n : (36:UInt64).toNat = 36 := rfl
  have sep : ((m+47).toNat + 36 ≤ (ix+16).toNat || (ix+16).toNat + 36 ≤ (m+47).toNat) = true := by
    simp only [Bool.or_eq_true,decide_eq_true_eq]; exact apart
  simp only [memcpy,sysMemcpy,copied,n,sep,decide_eq_true h.src,decide_eq_true h.dst]
  rfl

theorem keepRevision (s : SvmState) (m st ix : Ptr) (h : Layout m st ix) :
    (copied s m ix).readU64 (st+42) = s.readU64 (st+42) := by
  apply MemBytes.readU64_of_mem_eq h.rev
  intro x lo hi
  apply memCopyBytes_outside _ _ _ x _ h.dst
  unfold inSpanNat
  have k := h.keep
  omega

def feed (s : SvmState) (ix : Ptr) :=
  s.readU64 (ix+16) ||| s.readU64 (ix+24) ||| s.readU64 (ix+32) ||| s.readU64 (ix+40)

def permitted (s : SvmState) (st ix : Ptr) : Bool :=
  s.readU64 (st+42) == s.readU64 (ix+8) && s.readU8 (st+50) == 0 &&
  feed s ix != 0 && s.readU16 (ix+48) ≤ 10000 &&
  s.readU16 (ix+50) < 10000 && s.readU16 (ix+50) ≤ s.readU16 (ix+48)

theorem configStep (s : SvmState) (m st ix : Ptr) (h : Layout m st ix) :
    Govern.configure m st ix s =
    if permitted s st ix then
      match Transfer.next (s.readU64 (st+42)) with
      | none => .err 6010 (copied s m ix)
      | some n => .ok () ((copied s m ix).writeU64 (st+42) n)
    else .err 6007 s := by
  by_cases pass : permitted s st ix = true <;>
    unfold permitted feed at pass ⊢ <;>
    simp only [Govern.configure,Bind.bind,SolanaM.bind,loadU16,rawLoadU16,loadU64,rawLoadU64,
      loadU8,rawLoadU8,SolanaM.require,pass,Bool.false_eq_true,ite_true,ite_false,
      SolanaM.pure,SolanaM.fail,copyStep s m st ix h,OwnerProof.bumpStep,keepRevision s m st ix h] <;> rfl

theorem copyReadback (s : SvmState) (m st ix : Ptr) (h : Layout m st ix)
    {post : SvmState} (ok : Govern.configure m st ix s = .ok () post) :
    (post.readU64 (st+42)).toNat = (s.readU64 (st+42)).toNat + 1 ∧
    (∀ i : Nat, i < 36 → post.mem (m+47+UInt64.ofNat i) = s.mem (ix+16+UInt64.ofNat i)) ∧
    (∀ p, ¬ inSpanNat (m+47) 36 p → ¬ inSpanNat (st+42) 8 p → post.mem p = s.mem p) := by
  rw [configStep s m st ix h] at ok
  split at ok
  · split at ok
    · contradiction
    · next n hn =>
      cases ok
      rw [SvmState.readU64_writeU64_same]
      refine ⟨Transfer.next_iff.mp hn,?_,?_⟩
      · intro i hi
        have dst := h.dst
        have keep := h.keep
        have val : (m+47+UInt64.ofNat i).toNat = (m+47).toNat + i :=
          u64_add_ofNat_toNat_noWrap (by omega)
        rw [MemBytes.writeU64_mem_outside _ _ _ _ h.rev (by omega)]
        have sub : m+47+UInt64.ofNat i-(m+47) = UInt64.ofNat i := by grind
        simp only [copied,memCopyBytes,sub,UInt64.toNat_ofNat',Nat.mod_eq_of_lt
          (show i < 2^64 by omega),ite_eq_left hi]
      · intro p left right
        unfold inSpanNat at right
        rw [MemBytes.writeU64_mem_outside _ _ _ _ h.rev (by omega)]
        exact memCopyBytes_outside _ _ _ _ _ h.dst left
  · contradiction

theorem configAccepts (s : SvmState) (m st ix : Ptr) (h : Layout m st ix) :
    Success (Govern.configure m st ix s) ↔ permitted s st ix = true ∧
      ∃ x : UInt64, x.toNat = (s.readU64 (st+42)).toNat + 1 := by
  rw [configStep s m st ix h]
  simp only [Success,← Transfer.next_iff]
  cases Transfer.next (s.readU64 (st+42)) <;> cases permitted s st ix <;> simp

theorem configAgreement (s : SvmState) (m st ix : Ptr) (h : Layout m st ix)
    (market state : Raw) (key : CashAccounts.Key)
    (current : s.readU8 (st+50) = byte state 50)
    (rev : s.readU64 (st+42) = word state 42)
    (address : key = 0 ↔ s.readU64 (ix+16) = 0 ∧ s.readU64 (ix+24) = 0 ∧
      s.readU64 (ix+32) = 0 ∧ s.readU64 (ix+40) = 0) :
    Success (Govern.configure m st ix s) ↔
      ∃ a b, Governance.configure market state (s.readU64 (ix+8)) key
        (s.readU16 (ix+48)).toNat (s.readU16 (ix+50)).toNat = some (a,b) := by
  have zero : feed s ix = 0 ↔ key = 0 := by
    simp only [feed,UInt64.or_eq_zero_iff,address,and_assoc]
  rw [configAccepts s m st ix h]
  have ten : (10000:UInt16).toNat = 10000 := rfl
  simp only [Governance.configuration,permitted,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,
    current,rev,Ne,zero,decide_eq_true_eq,UInt16.le_iff_toNat_le,UInt16.lt_iff_toNat_lt,ten]
  constructor
  · rintro ⟨⟨⟨⟨⟨⟨eq,live⟩,valid⟩,im⟩,mm⟩,le⟩,x,hx⟩
    rw [eq] at hx
    exact ⟨_,_,eq,live,valid,le,im,mm,x,hx,rfl,rfl⟩
  · rintro ⟨_,_,eq,live,valid,le,im,mm,x,hx,_,_⟩
    rw [← eq] at hx
    exact ⟨⟨⟨⟨⟨⟨eq,live⟩,valid⟩,im⟩,mm⟩,le⟩,x,hx⟩

structure Image (s : SvmState) (st ix : Ptr) (state : Raw) (xs : Wire.Bytes) : Prop where
  current : s.readU8 (st+50) = byte state 50
  revision : s.readU64 (st+42) = word state 42
  expected : s.readU64 (ix+8) = UInt64.ofNat (Wire.read xs 8 8)
  wordAt : ∀ i : UInt64, 16 ≤ i → i ≤ 40 → (s.readU64 (ix+i)).toNat = Wire.read xs i.toNat 8
  initial : (s.readU16 (ix+48)).toNat = Wire.read xs 48 2
  maintenance : (s.readU16 (ix+50)).toNat = Wire.read xs 50 2

theorem feedZero {s : SvmState} {st ix : Ptr} {state : Raw} {xs : Wire.Bytes}
    (image : Image s st ix state xs) :
    BitVec.ofNat 256 (Wire.read xs 16 32) = 0 ↔ s.readU64 (ix+16) = 0 ∧
      s.readU64 (ix+24) = 0 ∧ s.readU64 (ix+32) = 0 ∧ s.readU64 (ix+40) = 0 := by
  have bound : Wire.read xs 16 32 < 2^256 := OwnerDelegate.readBound xs 16 32
  have single (i : UInt64) (lo : 16 ≤ i) (hi : i ≤ 40) :
      s.readU64 (ix+i) = 0 ↔ Wire.read xs i.toNat 8 = 0 := by
    rw [← UInt64.toNat_inj,image.wordAt i lo hi,UInt64.toNat_zero]
  rw [← BitVec.toNat_inj,BitVec.toNat_ofNat,Nat.mod_eq_of_lt bound,
    show (0 : BitVec 256).toNat = 0 by rfl,OwnerFrame.zeroRange xs 16 8 24,
    OwnerFrame.zeroRange xs _ 8 16,OwnerFrame.zeroRange xs _ 8 8,
    single 16 (by decide) (by decide),single 24 (by decide) (by decide),
    single 32 (by decide) (by decide),single 40 (by decide) (by decide)]
  rfl

theorem signedConfig {s : SvmState} {m st ix : Ptr} {state : Raw} {xs : Wire.Bytes}
    (g p d market : Raw) (h : Layout m st ix) (image : Image s st ix state xs)
    (tag : xs.take 8 = [235,252,189,200,118,201,5,252]) (len : xs.length = 52) :
    Success (Govern.configure m st ix s) ↔
      ∃ z, GovernContract.Configure xs g p d market state z := by
  rw [configAgreement s m st ix h market state _ image.current image.revision (feedZero image),
    image.expected,image.initial,image.maintenance]
  simp only [Governance.configuration,GovernContract.Configure,tag,len]
  constructor
  · rintro ⟨_,_,rev,off,valid,le,im,mm,x,hx,_,_⟩
    exact ⟨_,trivial,trivial,rev,off,valid,le,im,mm,x,hx,rfl⟩
  · rintro ⟨_,_,_,rev,off,valid,le,im,mm,x,hx,_⟩
    exact ⟨_,_,rev,off,valid,le,im,mm,x,hx,rfl,rfl⟩

theorem signedStatus (s : SvmState) (st ix : Ptr) (g p d m state : Raw) (xs : Wire.Bytes)
    (fits : st.toNat + 51 ≤ 2^64)
    (old : s.readU8 (st+50) = byte state 50) (rev : s.readU64 (st+42) = word state 42)
    (expected : s.readU64 (ix+8) = UInt64.ofNat (Wire.read xs 8 8))
    (status : s.readU8 (ix+16) = UInt8.ofNat (Wire.read xs 16 1))
    (tag : xs.take 8 = [101,175,83,107,200,141,155,182]) (len : xs.length = 17) :
    Success (Govern.setStatus st ix s) ↔
      ∃ z, GovernContract.StatusChange xs g p d m state z := by
  rw [statusAgreement s st ix state fits old rev,expected,status]
  simp only [Governance.statusChange,GovernContract.StatusChange,tag,len]
  constructor
  · rintro ⟨_,r,legal,x,hx,_⟩
    exact ⟨_,trivial,trivial,r,legal,x,hx,rfl⟩
  · rintro ⟨_,_,_,r,legal,x,hx,_⟩
    exact ⟨_,r,legal,x,hx,rfl⟩

end Program.GovernCopy
