import Venue.OwnerContract

/-! Ordered custom refusals after decoding the canonical schema-7 accounts.
A framework refusal is a separate outcome with no invented custom code. -/
namespace Venue.OwnerFault
open CashAccounts CashWire RiskWire Wire

inductive Fault where
  | framework
  | custom (number : Nat)
  deriving DecidableEq

abbrev Rule := Bool × Fault

def first : List Rule → Option Fault
  | [] => none
  | (pass,code) :: rest => if pass then first rest else some code

theorem first_pass (b : Bool) (f : Fault) (xs : List Rule) :
    first ((b,f)::xs) = none ↔ b = true ∧ first xs = none := by
  cases b <;> simp [first]

theorem priority (xs : List Rule) (f : Fault) :
    first xs = some f ↔ ∃ before after : List Rule,
      xs = before ++ (false,f) :: after ∧ ∀ rule ∈ before, rule.1 = true := by
  induction xs with
  | nil => simp [first]
  | cons p xs ih =>
    obtain ⟨b,c⟩ := p
    constructor
    · cases b with
      | false =>
        simp only [first, Bool.false_eq_true, ite_false, Option.some.injEq]
        intro h
        exact ⟨[],xs,by simp [h]⟩
      | true =>
        simp only [first,ite_true,ih]
        rintro ⟨l,r,h,ok⟩
        refine ⟨(true,c)::l,r,by simp [h],?_⟩
        intro rule hr
        rcases List.mem_cons.mp hr with rfl|hr
        · rfl
        · exact ok rule hr
    · rintro ⟨_|⟨a,l⟩,after,eq,h⟩
      · simp at eq
        rcases eq with ⟨⟨rfl,rfl⟩,rfl⟩
        rfl
      · rw [List.cons_append,List.cons.injEq] at eq
        obtain ⟨rfl,he⟩ := eq
        have hb : b = true := h (b,c) (by simp)
        simp only [first,hb,ite_true,ih]
        exact ⟨l,after,he,fun rule hr => h rule (by simp [hr])⟩

def revision (m : Raw) : Rule := ((Transfer.next (word m 101)).isSome,.custom 6010)

def grant (r : Runtime) (now : Clock) (o m : Raw) (ix : Bytes) : List Rule :=
  [(Owner.margin r o m,.custom 6005),
   (Owner.permits (byte m 79 == 1) (BitVec.ofNat 256 (read ix 8 32)) (signed ix 40 8) now.time
      (UInt8.ofNat (read ix 48 1)),.custom 6001), revision m]

def retire (r : Runtime) (o m : Raw) : List Rule :=
  [(Owner.margin r o m,.custom 6005),
   (byte m 79 == 0 && Owner.clear m && word m 83 == 0 && read m.data 99 2 == 0,.custom 6012),
   revision m]

def position (r : Runtime) (o m p : Raw) : List Rule :=
  [(Owner.margin r o m && byte m 78 == 0 && byte m 79 == 0,.custom 6006),
   (Owner.isolated r o m p,.custom 6005)]

def close (r : Runtime) (o m p : Raw) : List Rule :=
  position r o m p ++ [(word p 45 == 0 && Owner.flat p,.custom 6012),
   (0 < read m.data 99 2,.custom 6010),((Transfer.next (word p 129)).isSome,.custom 6010),
   revision m]

def send (r : Runtime) (o m d : Raw) (n : UInt64) : List Rule :=
  [(Owner.margin r o m,.custom 6005),
   (Owner.margin r o d && m.account.key != d.account.key && key m 10 == key d 10,.custom 6008),
   (Owner.clear m,.custom 6012),
   (Transfer.allowed Custody.limit (word m 83) (word d 83) n,.custom 6009),
   revision m,revision d]

def move (r : Runtime) (o m p : Raw) (n : UInt64) (into : Bool) : List Rule :=
  position r o m p ++ [(Owner.clear m && Owner.flat p,.custom 6012),
    (Transfer.allowed Custody.limit (if into then word m 83 else word p 45)
      (if into then word p 45 else word m 83) n,.custom 6009),revision m]

def attach (r : Runtime) (o m a : Raw) : List Rule :=
  let id := UInt32.ofNat (read a.data 42 4)
  [(Owner.margin r o m && byte m 78 == 1 &&
     schema r a 83 [219,190,213,55,0,227,198,154] && key a 10 == key m 10 &&
     byte a 46 == 1 && r.derive (.market id) (byte a 9) == some a.account.key,.custom 6006),
    (word m (154 + 96*read m.data 150 4) == 0,.custom 6042),
    ((Membership.slots m).length < 16,.custom 6011),
    (!((Membership.slots m).map Prod.fst).contains id.toNat,.custom 6007),revision m]

theorem end_pass : first [] = none := rfl

theorem delegateValid (r : Runtime) (now : Clock) (o m : Raw) (ix : Bytes) :
    first (grant r now o m ix) = none ↔
    Owner.margin r o m = true ∧ (Owner.delegate m ix now.time).isSome = true := by
  simp [grant,revision,first_pass,end_pass,Owner.delegate,Option.isSome_iff_exists,
    Option.bind_eq_some_iff,OwnerContract.guarded]
  grind

theorem retireValid (r : Runtime) (o m : Raw) :
    first (retire r o m) = none ↔
    Owner.margin r o m = true ∧ (Owner.closeMargin m).isSome = true := by
  simp [retire,revision,first_pass,end_pass,Owner.closeMargin,Option.isSome_iff_exists,
    Option.bind_eq_some_iff,OwnerContract.guarded]
  grind

theorem closeValid (r : Runtime) (o m p : Raw) :
    first (close r o m p) = none ↔
    Owner.isolated r o m p = true ∧ (Owner.closeIsolated m p).isSome = true := by
  simp [close,position,revision,first_pass,end_pass,Owner.closeIsolated,Option.isSome_iff_exists,
    Option.bind_eq_some_iff,OwnerContract.guarded,Owner.isolated]
  grind

theorem allowed (src dst n : UInt64) :
    (∃ x, Transfer.move Custody.limit src dst n = some x) ↔
      Transfer.allowed Custody.limit src dst n = true := by
  unfold Transfer.move
  split <;> simp_all

theorem sendValid (r : Runtime) (o m d : Raw) (n slot : UInt64) :
    first (send r o m d n) = none ↔
    Owner.shares r o m d = true ∧ (Owner.internal o m d slot n).isSome = true := by
  simp [send,Owner.shares,revision,first_pass,end_pass,Owner.internal,Option.isSome_iff_exists,
    Option.bind_eq_some_iff,← allowed]
  grind

theorem moveValid (r : Runtime) (o m p : Raw) (n slot : UInt64) (into : Bool) :
    first (move r o m p n into) = none ↔
    Owner.isolated r o m p = true ∧ (Owner.movePosition o m p slot n into).isSome = true := by
  simp [move,position,revision,first_pass,end_pass,Owner.movePosition,Option.isSome_iff_exists,
    Option.bind_eq_some_iff,OwnerContract.guarded,Owner.isolated,← allowed]
  grind

theorem attachValid (r : Runtime) (o m a : Raw) :
    first (attach r o m a) = none ↔ (Membership.run r o m a).isSome = true := by
  simp [attach,revision,first_pass,end_pass,Membership.run,Membership.update,Membership.add,
    Option.isSome_iff_exists,Option.bind_eq_some_iff,OwnerContract.guarded]
  grind

def rejected : List Rule := [(false,.framework)]

def checks (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) : List Rule :=
  let tag := ix.take 8
  let n := UInt64.ofNat (read ix 8 8)
  match xs with
  | [o,m] =>
    if tag == [235,101,189,179,81,132,201,101] && ix.length == 8 then retire r o m
    else if tag == [242,30,46,76,108,235,128,181] && ix.length == 49 then grant r now o m ix
    else rejected
  | [o,m,p] =>
    if ix == [116,223,191,72,63,82,23,90] then attach r o m p
    else if tag == [165,37,22,127,153,115,111,40] && ix.length == 16 then send r o m p n
    else if tag == [59,143,135,241,48,167,78,170] && ix.length == 8 then close r o m p
    else if tag == [32,128,119,131,82,186,232,187] && ix.length == 17 && read ix 16 1 ≤ 1 then
      move r o m p n (read ix 16 1 == 1)
    else rejected
  | _ => rejected

theorem pairValid (r : Runtime) (now : Clock) (ix : Bytes) (o m : Raw) :
    first (checks r now ix [o,m]) = none ↔
      (Membership.dispatch r now ix [o,m]).isSome = true := by
  by_cases ht : ix = [116,223,191,72,63,82,23,90]
  · subst ix
    simp [checks,rejected,first_pass,Membership.dispatch]
  simp [checks,Membership.dispatch,ht,Owner.dispatch]
  split
  · next h =>
    simp [retireValid,Option.isSome_iff_exists,Option.bind_eq_some_iff,OwnerContract.guarded]
    grind
  · next h =>
    split
    · next k =>
      simp [delegateValid,Option.isSome_iff_exists,Option.bind_eq_some_iff,OwnerContract.guarded,k]
      grind
    · next k =>
      simp [rejected,first_pass,Option.isSome_iff_exists,Option.bind_eq_some_iff,
        OwnerContract.guarded,k]

theorem tripleValid (r : Runtime) (now : Clock) (ix : Bytes) (o m p : Raw) :
    first (checks r now ix [o,m,p]) = none ↔
      (Membership.dispatch r now ix [o,m,p]).isSome = true := by
  simp [checks,Membership.dispatch,Owner.dispatch]
  split
  · simp [attachValid,Option.isSome_iff_exists,Option.bind_eq_some_iff]
    grind
  split
  · rw [sendValid r o m p _ (UInt64.ofNat now.slot)]
    simp [Option.isSome_iff_exists,Option.bind_eq_some_iff,OwnerContract.guarded]
    grind
  split
  · simp [closeValid,Option.isSome_iff_exists,Option.bind_eq_some_iff,OwnerContract.guarded]
    grind
  split
  · next h =>
    rw [moveValid r o m p _ (UInt64.ofNat now.slot)]
    simp [Option.isSome_iff_exists,Option.bind_eq_some_iff,OwnerContract.guarded,h]
    grind
  · next h =>
    simp [rejected,first_pass,Option.isSome_iff_exists,Option.bind_eq_some_iff,
      OwnerContract.guarded,h]

theorem valid (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) :
    first (checks r now ix xs) = none ↔ (Membership.dispatch r now ix xs).isSome = true := by
  rcases xs with _|⟨o,_|⟨m,_|⟨p,_|⟨a,rest⟩⟩⟩⟩
  · unfold Membership.dispatch; split <;> simp [checks,rejected,first_pass,Owner.dispatch]
  · unfold Membership.dispatch; split <;> simp [checks,rejected,first_pass,Owner.dispatch]
  · exact pairValid r now ix o m
  · exact tripleValid r now ix o m p
  · unfold Membership.dispatch; split <;> simp [checks,rejected,first_pass,Owner.dispatch]

theorem rollback (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) (f : Fault)
    (err : first (checks r now ix xs) = some f) :
    OwnerContract.receipt r now ix xs = (false,xs,[]) := by
  have h := valid r now ix xs
  rw [err] at h
  unfold OwnerContract.receipt
  cases he : Membership.dispatch r now ix xs <;> simp_all

end Venue.OwnerFault
