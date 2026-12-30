import PackedSibling

namespace Program.PackedExplain
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (reconciled indexed)
open AccountView (dataPtr)
open CollectSequence (bind)
open GovernProof (Success)
open GovernCheck (Spec)
variable {s t : SvmState} {m pos z pid count : Ptr} {a b c d other : Row} {k : Key}
    {rt : StartRule.Runtime} {tail : List Row} {len : Ptr} {r : Ptr} {n : UInt8} {h : Ptr}

def depth : List Row → Nat
  | [_] => 120
  | _ => 0

theorem first (data : BytesAt s (dataPtr pos) c.raw.data) (len : c.raw.data.length = 157) :
    Spec s (PackedStart.explain z m pos pid 5 n s) 0
      (reconciled rt b.raw c.raw n [] = true) := by
  have held : s.readU64 (dataPtr pos+137) = word c.raw 137 := OwnerRead.wordAt data 137 (by omega)
  have num : s.readU32 (dataPtr pos+145) = 0 ↔ read c.raw.data 145 4 = 0 := by
    rw [← UInt32.toNat_inj,← read32 data 145 (by omega)];rfl
  have op (t : SvmState) : PackedStart.explain z m pos pid 5 n s = .ok () t ↔
      reconciled rt b.raw c.raw n [] = true ∧ t = s := by
    simp [PackedStart.explain,bind_ok_iff,loadU32_ok_iff,loadU64_ok_iff,
      require_ok_iff,PackedObligation.empty,num,held,and_assoc]
  constructor
  · simp [Success,op]
  · intro t ok
    have := ((op t).mp ok).2
    subst t
    exact ⟨rfl,fun _ _ => rfl,rfl⟩

theorem suffix (cursor : AccountView.nextCursor z s = .ok r s) (more : count ≠ 5) :
    PackedStart.explain z m pos pid count n s = .ok () t ↔
      count = 6 ∧ PackedStart.sibling r m pos pid n s = .ok () t := by
  rw [PackedStart.explain,beq_eq_false_iff_ne.mpr more]
  simp only [Bool.false_eq_true,ite_false,bind cursor]
  simp only [bind_ok_iff,OwnerContext.one,rawLoadU8,SvmStep.ok.injEq,require_ok_iff,
    Bool.and_eq_true,bne_iff_ne,beq_iff_eq]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,⟨six,rfl⟩,ok⟩
    exact ⟨six,ok⟩
  · rintro ⟨six,ok⟩
    have k := ok
    rw [PackedStart.sibling,bind_ok_iff] at k
    obtain ⟨⟨⟩,_,h,_⟩ := k
    have mark := ((requireNonDup_ok_iff ..).mp h).1
    exact ⟨_,_,⟨rfl,rfl⟩,_,⟨by rw [SvmState.readU8,mark];decide,rfl⟩,_,⟨six,rfl⟩,ok⟩

theorem excess (cursor : AccountView.nextCursor z s = .ok r s) (more : count ≠ 5)
    (many : count ≠ 6) :
    Spec s (PackedStart.explain z m pos pid count n s) 0
      (reconciled rt b.raw c.raw n (a::d::tail) = true) := by
  constructor
  · simp [Success,suffix cursor more,many,reconciled]
  · intro t ok
    exact (many ((suffix cursor more).mp ok).1).elim

theorem second (cursor : AccountView.nextCursor z s = .ok r s)
    (view : s.mem r = ABI.nonDupMarker → PackedSibling.Context s r m pos pid rt b c other n)
    (original : indexed rt b.raw c.raw other.raw n → s.mem r = ABI.nonDupMarker) :
    Spec s (PackedStart.explain z m pos pid 6 n s) 120
      (reconciled rt b.raw c.raw n [other] = true) := by
  have op (t : SvmState) : PackedStart.explain z m pos pid 6 n s = .ok () t ↔
      PackedStart.sibling r m pos pid n s = .ok () t := by
    rw [suffix cursor (by decide),and_iff_right rfl]
  have orig (t : SvmState) (ok : PackedStart.sibling r m pos pid n s = .ok () t) :
      s.mem r = ABI.nonDupMarker := by
    rw [PackedStart.sibling,bind_ok_iff] at ok
    obtain ⟨⟨⟩,_,h,_⟩ := ok
    exact ((requireNonDup_ok_iff ..).mp h).1
  constructor
  · simp only [Success,op]
    constructor
    · rintro ⟨t,ok⟩
      exact (PackedSibling.checked (view (orig _ ok))).iff.mp ⟨_,ok⟩
    · intro ok
      exact (PackedSibling.checked (view (original (PackedObligation.sibling.mp ok).1))).iff.mpr ok
  · intro t ok
    have yes := (op _).mp ok
    exact (PackedSibling.checked (view (orig _ yes))).frame _ yes

end Program.PackedExplain
