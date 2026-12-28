import Venue.OwnerBook

/-! Value every cross slot at the same external prices, funding indices
and rates before and after insertion. This does not assume that a new
market has supplied the accounts needed to execute a withdrawal. -/
namespace Venue.AttachmentRisk
open Venue.Membership Wire CashWire RiskWire Portfolio Rivalt.Risk

structure Terms where
  price : Int
  index : Int
  initial : Int
  maintenance : Int

abbrev Book := UInt32 → Terms

def row (book : Book) (slot : Slot) : Row :=
  let id := UInt32.ofNat slot.1
  let t := book id
  let leg : Leg := ⟨signed slot.2 4 8, signed slot.2 12 16, signed slot.2 44 16,
    signed slot.2 60 16, signed slot.2 28 16⟩
  ⟨id,leg,t.price,t.index,t.initial,t.maintenance⟩

def rows (book : Book) (m : Raw) := (slots m).map (row book)

theorem field (data : Bytes) (base off n : Nat) (fits : off+n ≤ 96) :
    signed ((data.drop base).take 96) off n = signed data (base+off) n := by
  have value : read ((data.drop base).take 96) off n = read data (base+off) n := by
    rw [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (by omega),
      List.drop_drop,Wire.read]
  rw [signed,signed,value]

theorem rowAt (book : Book) (m : Raw) (i : Nat) (hi : i < (rows book m).length) :
    (rows book m)[i].market = marketAt m i ∧ (rows book m)[i].leg = readLeg m i := by
  simp only [rows,slots,List.getElem_map,List.getElem_range,row,UInt32.ofNat_toNat,readLeg,
    field _ _ 4 8 (by decide),field _ _ 12 16 (by decide),field _ _ 44 16 (by decide),
    field _ _ 60 16 (by decide),field _ _ 28 16 (by decide),and_self]

theorem emptyLeg (book : Book) (id : UInt32) :
    (row book (fresh id)).leg = ⟨0,0,0,0,0⟩ := by
  have tail : (fresh id).2.drop 4 =
      List.replicate 72 0 ++ encode 8 1 ++ List.replicate 12 0 := by
    simp [fresh,List.append_assoc,width]
  have empty (i n : Nat) (lo : 4 ≤ i) (hi : i+n ≤ 76) : signed (fresh id).2 i n = 0 := by
    have data : read (fresh id).2 i n = 0 := by
      rw [Wire.read,show i = 4+(i-4) by omega,← List.drop_drop,tail,List.append_assoc,
        List.drop_append_of_le_length (by simp; omega),List.take_append_of_le_length
          (by simp; omega),List.drop_replicate,List.take_replicate,OwnerBook.zeros]
    rw [signed,data,ite_eq_left (by have : 0 < 256^n := Nat.pow_pos (by decide); omega)]
    rfl
  simp only [row,empty 4 8 (by decide) (by decide),empty 12 16 (by decide) (by decide),
    empty 44 16 (by decide) (by decide),empty 60 16 (by decide) (by decide),
    empty 28 16 (by decide) (by decide)]

theorem lossesSum (xs : List Int) : losses xs = (xs.map (fun x => min x 0)).sum := by
  induction xs with
  | nil => rfl
  | cons x xs ih => simp only [losses,List.map_cons,List.sum_cons,ih]

def Changed (book : Book) (m post : Raw) (id : UInt32) :=
  (rows book post).Perm (row book (fresh id) :: rows book m)

theorem sameSum {xs ys : List Int} (p : xs.Perm ys) : xs.sum = ys.sum := by
  induction p with
  | nil => rfl
  | cons _ _ ih => simp only [List.sum_cons,ih]
  | swap => simp only [List.sum_cons]; omega
  | trans _ _ a b => exact a.trans b

theorem neutral {book : Book} {m post : Raw} {id : UInt32}
    (perm : Changed book m post id) (f : Row → Int)
    (zero : f (row book (fresh id)) = 0) :
    ((rows book post).map f).sum = ((rows book m).map f).sum := by
  unfold Changed at perm
  rw [sameSum (perm.map f),List.map_cons,List.sum_cons,zero,Int.zero_add]

theorem capacityEq {book : Book} {m post : Raw} {id : UInt32}
    (perm : Changed book m post id) (cash held : Int) :
    capacity cash held (rows book post) = capacity cash held (rows book m) := by
  have charges := neutral perm due (by simp [due,pending,emptyLeg])
  have margin := neutral perm requirement (by simp [requirement,emptyLeg])
  have negatives := neutral perm (fun x => min (claim (settled x) x.price x.index) 0)
    (by simp [claim,settled,pending,emptyLeg])
  simp only [capacity,debt,initial,claims,lossesSum,List.map_map,Function.comp_def,
    charges,margin,negatives]

def inMarket (mid : UInt32) (f : Row → Int) (x : Row) : Int :=
  if x.market = mid then f x else 0

def lots (x : Row) := x.leg.q
def marked (x : Row) := claim x.leg x.price x.index
def contribution (x : Row) := health x.leg 0 x.price x.index x.maintenance

def total (book : Book) (m : Raw) (mid : UInt32) (f : Row → Int) :=
  ((rows book m).map (inMarket mid f)).sum

theorem marketEq {book : Book} {m post : Raw} {id : UInt32}
    (perm : Changed book m post id) (mid : UInt32) :
    total book post mid lots = total book m mid lots ∧
    total book post mid marked = total book m mid marked ∧
    total book post mid contribution = total book m mid contribution := by
  refine ⟨neutral perm _ ?_,neutral perm _ ?_,neutral perm _ ?_⟩ <;>
    simp [inMarket,lots,marked,contribution,claim,health,emptyLeg]

theorem unchanged {r : CashAccounts.Runtime} {o m a post : Raw} (book : Book)
    (sorted : (slots m).Pairwise before)
    (h : OwnerContract.Attached r o m a ([o,post,a],[])) :
    capacity (word post 83).toNat (word post 91).toNat (rows book post) =
      capacity (word m 83).toNat (word m 91).toNat (rows book m) ∧
    ∀ mid, total book post mid lots = total book m mid lots ∧
      total book post mid marked = total book m mid marked ∧
      total book post mid contribution = total book m mid contribution := by
  have size := h.1.1.2.2.2.1
  have dispatch := (OwnerContract.attach_iff r ⟨0,0⟩ o m a _).mpr h
  simp [Membership.dispatch,Membership.run,Option.bind_eq_some_iff,OwnerContract.guarded] at dispatch
  obtain ⟨_,ok⟩ := dispatch
  have perm := (SlotWire.readback size sorted ok).1
  have mapped : Changed book m post (UInt32.ofNat (read a.data 42 4)) := perm.map (row book)
  obtain ⟨ex,cash⟩ := OwnerBook.attachPreserved size sorted ok
  have reservation : word post 91 = word m 91 := by
    simp only [OwnerBook.exposure,Prod.mk.injEq] at ex
    exact ex.2.2.2.1
  rw [cash,reservation]
  exact ⟨capacityEq mapped _ _,marketEq mapped⟩

end Venue.AttachmentRisk
