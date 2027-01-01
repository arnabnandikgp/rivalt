import RankLength
import RouteAccepted

namespace Program.RankValidate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RankMenu (vectors)
open CollectSequence (bind)
open PackedBytes (atOffset)
variable {s t : SvmState} {p n makers q : Ptr} {msg : Bytes}
open RankHeader (offset decode validate)
variable {len : Ptr}

open RankLength (generations start entries Fits)
open RankVectors (Valid)

def Header (msg : Bytes) (makers q : Nat) :=
  1 ≤ makers ∧ makers ≤ 3 ∧ makers = generations msg ∧ 0 < q ∧
    1 ≤ entries msg ∧ entries msg ≤ 16

def Terms (msg : Bytes) (makers q : Nat) :=
  Fits msg ∧ Header msg makers q ∧ Valid (msg.drop (start msg)) makers q (entries msg)

theorem limits (im : BytesAt s p msg) (fit : Fits msg) (num : n.toNat = entries msg) :
    validate p makers q n s = .ok () t ↔
      (Header msg makers.toNat q.toNat ∧
        Valid (msg.drop (start msg)) makers.toNat q.toNat (entries msg)) ∧ t = s := by
  have hi := fit
  unfold Fits start at hi
  have count : (s.readU32 (p+8)).toNat = generations msg := read32 im 8 (by omega)
  let g := (s.readU32 (p+8)).toUInt64
  have args :
      (1 <= makers && makers <= 3 && makers == g && 0 < q && 1 <= n && n <= 16) = true ↔
        Header msg makers.toNat q.toNat := by
    simp only [Header,g,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,UInt64.lt_iff_toNat_lt,
      UInt64.le_iff_toNat_le,← UInt64.toNat_inj,num,UInt32.toNat_toUInt64,count,and_assoc]
    rfl
  have check (h : Header msg makers.toNat q.toNat) :
      vectors (p+offset makers) makers q n s = .ok () t ↔
        Valid (msg.drop (start msg)) makers.toNat q.toNat (entries msg) ∧ t = s := by
    have width : start msg + entries msg * 24 ≤ msg.length := fit
    have ptr : p+offset makers = atOffset p (start msg) := by
      rw [atOffset,start,← h.2.2.1,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat]
      rfl
    have bytes := RouteAccepted.part im (start msg) (by omega)
    rw [ptr,RankVectors.complete bytes (by rw [List.length_drop];omega),num]
  unfold g at args
  rw [validate,bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,args]
  constructor
  · rintro ⟨_,⟨hd,rfl⟩,op⟩
    obtain ⟨good,same⟩ := (check hd).mp op
    exact ⟨⟨hd,good⟩,same⟩
  · rintro ⟨⟨hd,good⟩,same⟩
    exact ⟨s,⟨hd,rfl⟩,(check hd).mpr ⟨good,same⟩⟩

theorem complete (im : BytesAt s p msg) (size : len.toNat = msg.length) :
    (do let n ← RankHeader.decode p len
        validate p makers q n) s = .ok () t ↔ Terms msg makers.toNat q.toNat ∧ t = s := by
  rw [bind_ok_iff]
  constructor
  · rintro ⟨n,u,read,op⟩
    obtain ⟨fits,num,rfl⟩ := (RankLength.table im size).mp read
    obtain ⟨⟨hd,good⟩,same⟩ := (limits im fits num).mp op
    exact ⟨⟨fits,hd,good⟩,same⟩
  · rintro ⟨⟨fits,hd,good⟩,same⟩
    have le := hd.2.2.2.2.2
    have num : (UInt64.ofNat (entries msg)).toNat = entries msg := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    exact ⟨_,s,(RankLength.table im size).mpr ⟨fits,num,rfl⟩,
      (limits im fits num).mpr ⟨⟨hd,good⟩,same⟩⟩

end Program.RankValidate
