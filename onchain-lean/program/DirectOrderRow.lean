import DirectOrderFill
import DirectOrderSignature

namespace Program.DirectOrderRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open FillIntentRows (count)
open DirectOrder (offset)
variable {s t : SvmState} {p n : Ptr} {msg : Bytes}
open DirectOrderFill (row)
open DirectOrderMenu (start)
open RankLength (entries generations)
open RankVector (value triple)
open PackedBytes (atOffset)
variable {i a b c r slot : Ptr}

def Chosen (msg : Bytes) (i a b c : Ptr) :=
  i.toNat < entries msg ∧ value a b c = triple (msg.drop (RankLength.start msg)) i.toNat

theorem complete (im : BytesAt s p msg) (fit : RankLength.Fits msg)
    (countEq : n.toNat = generations msg) :
    row p n i a b c s = .ok () t ↔ Chosen msg i a b c ∧ t = s := by
  have span := fit
  unfold RankLength.Fits RankLength.start at span
  have ptr : p+n*8+12 = atOffset p (generations msg*8+12) := by
    rw [← countEq,atOffset,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat,UInt64.add_assoc]
    rfl
  have count : (s.readU32 (p+n*8+12)).toUInt64.toNat = entries msg := by
    rw [ptr,UInt32.toNat_toUInt64]
    exact read32 im _ (by omega)
  have beg : p+RankHeader.offset n = atOffset p (RankLength.start msg) := by
    rw [atOffset,RankLength.start,← countEq,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat]
    rfl
  have sub := RouteAccepted.part im (RankLength.start msg) (by unfold RankLength.start;omega)
  have test (ok : i.toNat < entries msg) :
      let r := RankMenu.slot (p+RankHeader.offset n) i
      (a == s.readU64 (r+0) && b == s.readU64 (r+8) && c == s.readU64 (r+16)) = true ↔
        value a b c = triple (msg.drop (RankLength.start msg)) i.toNat := by
    dsimp only
    have same := RankVector.fields (n:=i) sub
      (by rw [List.length_drop];unfold RankLength.start;omega)
    rw [beg,← same]
    simp only [Bool.and_eq_true,beq_iff_eq,value,Prod.mk.injEq,UInt64.toNat_inj,and_assoc]
  dsimp only at test
  rw [row,bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,decide_eq_true_eq,UInt64.lt_iff_toNat_lt,count,Chosen]
  constructor
  · rintro ⟨_,⟨ok,rfl⟩,op⟩
    rw [bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
      bind (RouteRule.wordLoad ..),require_ok_iff,test ok] at op
    exact ⟨⟨ok,op.1⟩,op.2⟩
  · rintro ⟨⟨ok,equal⟩,same⟩
    refine ⟨s,⟨ok,rfl⟩,?_⟩
    rw [bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
      bind (RouteRule.wordLoad ..),require_ok_iff,test ok]
    exact ⟨equal,same⟩

theorem unique {j : Ptr} {qty makers : Nat} (ok : RankValidate.Terms msg makers qty)
    (first : Chosen msg i a b c) (second : Chosen msg j a b c) : i = j := by
  have eq := first.2.symm.trans second.2
  apply UInt64.toNat_inj.mp
  rcases Nat.lt_trichotomy i.toNat j.toNat with lt|same|gt
  · exact False.elim ((ok.2.2 _ second.1).2 _ lt eq.symm)
  · exact same
  · exact False.elim ((ok.2.2 _ first.1).2 _ gt eq)

end Program.DirectOrderRow
