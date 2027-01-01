import CohortCloseTail

namespace Program.CohortCloseAlias
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open CohortCloseTail (Tail marker next)
open CohortCloseSource (aliases)
open AccountView (nextCursor)
open StartInput (Input)
open BankTable (descriptor)
open CollectSequence (bind)
open CohortCloseInput (separate comparisons count)

theorem unique : CohortCloseSource.unique p s = .ok () t ↔
    s.readU8 p = ABI.nonDupMarker ∧ t = s := by
  simp [CohortCloseSource.unique,bind_ok_iff,rawLoadU8,requireNonDup_ok_iff,SvmState.readU8]
  grind

def more (first n : Ptr) : SolanaM Unit := do
  if n > 1 then
    let second ← nextCursor first
    CohortCloseSource.unique second
    if n > 2 then CohortCloseSource.unique (← nextCursor second)

theorem test :
    aliases p n s = .ok () t ↔
    (1 ≤ n.toNat ∧ n.toNat ≤ 3) ∧ s.readU8 p = ABI.nonDupMarker ∧ more p n s = .ok () t := by
  have parts : aliases p n = (do
    SolanaM.require (n <= 64) 6011
    SolanaM.require (n > 0) 6022
    CohortCloseSource.unique p
    more p n
    SolanaM.require (n <= 3) 6028 : SolanaM Unit) := by
    simp only [aliases,more]
    by_cases a : 1 < n <;> by_cases d : 2 < n <;>
      simp only [gt_iff_lt,a,d,ite_true,ite_false,GovernRole.assoc] <;> rfl
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,unique,
    gt_iff_lt,UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt,show (0:Ptr).toNat = 0 by rfl,
    show (64:Ptr).toNat = 64 by rfl,show (3:Ptr).toNat = 3 by rfl]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨lo,rfl⟩,_,⟨m,rfl⟩,_,yes,hi,rfl⟩
    exact ⟨⟨by omega,hi⟩,m,yes⟩
  · rintro ⟨⟨lo,hi⟩,m,yes⟩
    exact ⟨_,⟨by omega,rfl⟩,_,⟨by omega,rfl⟩,_,⟨m,rfl⟩,_,yes,hi,rfl⟩

variable (h : Input s p len xs rt (b.list tail))
include h

theorem qty : (slots p len xs).n.toNat = tail.length := by
  have n := count h
  have size := h.bank.wire.lenLt64
  have eq : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt size]
  change (UInt64.ofNat xs.length - 23).toNat = _
  rw [u64_sub_toNat_noWrap (by rw [eq];change 23 ≤ _;omega),eq,
      show (23:Ptr).toNat = 23 by rfl]
  omega

variable (z : Tail s t p xs)
include z

theorem second (hi : 2 ≤ tail.length) (orig : (descriptor xs 23).isDup = false) :
    more (accPtr p xs 23) 2 t = .ok () u ↔ (descriptor xs 24).isDup = false ∧ u = t := by
  have sz := count h
  have first := next h z (i:=23) (by decide) (by omega) orig
  rw [more,ite_eq_left (by decide),bind first]
  have ok := marker h z (i:=24) (by decide) (by omega)
  simp only [SvmState.readU8] at ok
  simp [unique,ok]

theorem third (hi : 3 ≤ tail.length) (orig : (descriptor xs 23).isDup = false) :
    more (accPtr p xs 23) 3 t = .ok () u ↔
      (descriptor xs 24).isDup = false ∧ (descriptor xs 25).isDup = false ∧ u = t := by
  have sz := count h
  have first := next h z (i:=23) (by decide) (by omega) orig
  rw [more,ite_eq_left (by decide),bind first,ite_eq_left (by decide)]
  have last (f : (descriptor xs 24).isDup = false) :=
    next h z (i:=24) (by decide) (by omega) f
  simp only [bind_ok_iff,OwnerContext.one,unique,marker h z (i:=24) (by decide) (by omega)]
  constructor
  · rintro ⟨_,⟨o,rfl⟩,pos,v,k,m,rfl⟩
    rw [last o] at k
    cases k
    exact ⟨o,(marker h z (i:=25) (by decide) (by omega)).mp m,rfl⟩
  · rintro ⟨o,r,rfl⟩
    exact ⟨_,⟨o,rfl⟩,_,_,last o,(marker h z (i:=25) (by decide) (by omega)).mpr r,rfl⟩

theorem complete (fixed : distinct (b.list []) = true) :
    aliases (slots p len xs).first (slots p len xs).n t = .ok () u ↔
      1 ≤ tail.length ∧ tail.length ≤ 3 ∧ distinct (b.list tail) = true ∧ u = t := by
  have pre := (separate h).mp fixed
  have sz := count h
  have width := qty h
  have sel : (slots p len xs).first = accPtr p xs 23 := rfl
  rw [sel,test,width,comparisons,h.count,← BankAlias.distinct h.canonical]
  have first (lo : 1 ≤ tail.length) := marker h z (i:=23) (by decide) (by omega)
  have one : more (accPtr p xs 23) 1 t = .ok () u ↔ u = t := by simp [more]
  constructor
  · rintro ⟨⟨lo,hi⟩,m,op⟩
    have a := (first lo).mp m
    refine ⟨lo,hi,?_⟩
    rcases (show tail.length = 1 ∨ tail.length = 2 ∨ tail.length = 3 by omega) with c|c|c
    · rw [show (slots p len xs).n = 1 from UInt64.toNat_inj.mp (width.trans c)] at op
      refine ⟨?_,one.mp op⟩
      intro i lt
      rcases (show i < 23 ∨ i = 23 by omega) with small|rfl
      · exact pre i small
      · exact a
    · rw [show (slots p len xs).n = 2 from UInt64.toNat_inj.mp (width.trans c)] at op
      obtain ⟨f,e⟩ := (second h z (by omega) a).mp op
      refine ⟨?_,e⟩
      intro i lt
      rcases (show i < 23 ∨ i = 23 ∨ i = 24 by omega) with small|rfl|rfl
      · exact pre i small
      · exact a
      · exact f
    · rw [show (slots p len xs).n = 3 from UInt64.toNat_inj.mp (width.trans c)] at op
      obtain ⟨f,g,e⟩ := (third h z (by omega) a).mp op
      refine ⟨?_,e⟩
      intro i lt
      rcases (show i < 23 ∨ i = 23 ∨ i = 24 ∨ i = 25 by omega) with small|rfl|rfl|rfl
      · exact pre i small
      · exact a
      · exact f
      · exact g
  · rintro ⟨lo,hi,diff,e⟩
    have a := diff 23 (by omega)
    refine ⟨⟨lo,hi⟩,(first lo).mpr a,?_⟩
    rcases (show tail.length = 1 ∨ tail.length = 2 ∨ tail.length = 3 by omega) with c|c|c
    · rw [show (slots p len xs).n = 1 from UInt64.toNat_inj.mp (width.trans c)]
      exact one.mpr e
    · rw [show (slots p len xs).n = 2 from UInt64.toNat_inj.mp (width.trans c)]
      exact (second h z (by omega) a).mpr ⟨diff _ (by omega),e⟩
    · rw [show (slots p len xs).n = 3 from UInt64.toNat_inj.mp (width.trans c)]
      exact (third h z (by omega) a).mpr ⟨diff _ (by omega),diff _ (by omega),e⟩

end Program.CohortCloseAlias
