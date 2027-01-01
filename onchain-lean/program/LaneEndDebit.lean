import LaneEndLedger

namespace Program.LaneEndDebit
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

open LaneEndLedger LaneEndSigns

def staged (s : SvmState) (l : Ptr) (cash : Raw) (amount : Ptr) :=
  LaneEndLedger.apply s l (word cash 44+amount) (word cash 60-amount) (word cash 68+1)

def result (s : SvmState) (m l : Ptr) (ma cash : Raw) (amount : Ptr) :=
  (staged s l cash amount).writeU64 (m+83) (word ma 83+amount)

def predict (s : SvmState) (m l : Ptr) (ma cash : Raw) (amount : Ptr) : SvmStep Unit :=
  if total (ledger cash) ≤ limit ∧ amount.toNat ≤ (ledger cash).settlement then
    if (ledger cash).sequence+1 < 2^64 then
      if read ma.data 83 8 + amount.toNat ≤ limit then .ok () (result s m l ma cash amount)
      else .err 6010 (staged s l cash amount)
    else .err 6010 s
  else .err 6013 s

theorem rootRoom (amount x : Ptr) :
    (amount <= 1000000000000000 && x <= 1000000000000000-amount) = true ↔
      x.toNat+amount.toNat ≤ limit := by
  have value : (1000000000000000:UInt64).toNat = limit := rfl
  simp only [Bool.and_eq_true,decide_eq_true_eq]
  by_cases a : amount ≤ 1000000000000000
  · rw [and_iff_right a,UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ a,value]
    rw [UInt64.le_iff_toNat_le,value] at a
    omega
  · have bad := a
    rw [UInt64.le_iff_toNat_le,value] at bad
    simp only [a,false_and,false_iff]
    omega

theorem more (x : UInt64) :
    (x != 0xffffffffffffffff) = true ↔ x.toNat+1 < 2^64 := by
  have := x.toNat_lt
  rw [bne_iff_ne,Ne,← UInt64.toNat_inj,
    show (0xffffffffffffffff : UInt64).toNat = 18446744073709551615 by rfl]
  omega

theorem raw (s : SvmState) (m l n : Ptr) :
    let a := s.readU64 (l+44)
    let f := s.readU64 (l+52)
    let b := s.readU64 (l+60)
    let q := s.readU64 (l+68)
    let t := LaneEndLedger.apply s l (a+n) (b-n) (q+1)
    let x := t.readU64 (m+83)
    LaneEndPay.credit m l n s =
      if (a <= 1000000000000000 && f <= 1000000000000000-a &&
          b <= 1000000000000000-a-f && n <= b) then
        if (q != 0xffffffffffffffff) then
          if (n <= 1000000000000000 && x <= 1000000000000000-n) then
            .ok () (t.writeU64 (m+83) (x+n))
          else .err 6010 t
        else .err 6010 s
      else .err 6013 s := by
  intro a f b q t x
  by_cases first : (a <= 1000000000000000 && f <= 1000000000000000-a &&
      b <= 1000000000000000-a-f && n <= b) = true
  · rw [ite_eq_left first]
    unfold a b f at first
    simp only [LaneEndPay.credit,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,
      first,ite_true,SolanaM.pure,Owner.bump]
    by_cases second : (q != 0xffffffffffffffff) = true
    · rw [ite_eq_left second,ite_eq_left second]
      simp only [SolanaM.pure,storeU64,rawStoreU64]
      by_cases third : (n <= 1000000000000000 && x <= 1000000000000000-n) = true
      · rw [ite_eq_left third]
        unfold x t LaneEndLedger.apply a b q at third
        rw [ite_eq_left third];rfl
      · rw [ite_eq_right third]
        unfold x t LaneEndLedger.apply a b q at third
        rw [ite_eq_right third];rfl
    · rw [ite_eq_right second,ite_eq_right second];rfl
  · rw [ite_eq_right first]
    unfold a b f at first
    simp only [LaneEndPay.credit,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,
      first];rfl

variable (h : Layout s m l ma cash)
include h

theorem run (n : Ptr) : LaneEndPay.credit m l n s = predict s m l ma cash n := by
  have z := h.size
  have a : s.readU64 (l+44) = word cash 44 := OwnerRead.wordAt h.balances 44 (by omega)
  have f : s.readU64 (l+52) = word cash 52 := OwnerRead.wordAt h.balances 52 (by omega)
  have b : s.readU64 (l+60) = word cash 60 := OwnerRead.wordAt h.balances 60 (by omega)
  have q : s.readU64 (l+68) = word cash 68 := OwnerRead.wordAt h.balances 68 (by omega)
  have r : (staged s l cash n).readU64 (m+83) = word ma 83 :=
    OwnerRead.wordAt (untouched h (word cash 44+n) (word cash 60-n) (word cash 68+1)) 83 (by have := h.acctSize;omega)
  rw [raw]
  simp only [a,b,f,q,LaneEndArithmetic.allocation,more,← staged.eq_def,r,rootRoom,wordNat,
    predict,total,ledger,result]
  have same {α : Type} (p : Prop) {d e : Decidable p} (a b c f : α) (ac : a = c) (bf : b = f) :
      @ite α p d a b = @ite α p e c f := by rw [Subsingleton.elim d e,ac,bf]
  apply same
  · apply same
    · apply same <;> rfl
    · rfl
  · rfl

end Program.LaneEndDebit
