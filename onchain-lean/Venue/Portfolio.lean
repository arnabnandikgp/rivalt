import Rivalt.Cash
import Rivalt.Risk

/-! Unified whole-cash portfolio withdrawals. Signed quantities are in index
ticks. Portfolio admission uses one aggregate initial margin ceiling. -/
namespace Venue.Portfolio
open Rivalt Risk

abbrev unit : Int := 1000000000000
abbrev quantum : Int := 1000000
abbrev priceLimit : Int := 10^21
abbrev coefficientLimit : Int := 10^32

structure Row where
  market : UInt32
  leg : Leg
  price : Int
  index : Int
  initial : Int
  maintenance : Int

def within (x bound : Int) : Bool := -bound ≤ x && x ≤ bound

def validLeg (l : Leg) : Bool :=
  let size := (l.q.natAbs : Int)
  within l.q 100000000 && [l.basis, l.checkpoint, l.trading, l.funding].all
    (fun x => within x coefficientLimit) &&
  if l.q == 0 then l.basis == 0 && l.checkpoint == 0 else
    size * quantum ≤ l.basis * side l.q && l.basis * side l.q ≤ size * priceLimit &&
    l.basis % quantum == 0 && l.checkpoint % l.q == 0 &&
    within l.checkpoint (size * priceLimit)

def pending (x : Row) := x.leg.funding + x.leg.checkpoint - x.leg.q * x.index

def valid (x : Row) : Bool :=
  validLeg x.leg && within (pending x) coefficientLimit &&
  quantum ≤ x.price && x.price ≤ priceLimit && x.price % quantum == 0 &&
  within x.index priceLimit && 0 ≤ x.maintenance && x.maintenance < 10000 &&
  x.maintenance ≤ x.initial && x.initial ≤ 10000

def due (x : Row) := max 0 (-(x.leg.trading + pending x))

/-- Net opposite categories and pay every realized debit. A gain on an open
position is not realized by a withdrawal. -/
def settled (x : Row) : Leg :=
  let positive := max 0 (x.leg.trading + pending x)
  let trading := min positive (max 0 x.leg.trading)
  { x.leg with trading, funding := positive - trading, checkpoint := x.leg.q * x.index }

theorem settlement (x : Row) :
    let y := settled x
    y.q = x.leg.q ∧ y.basis = x.leg.basis ∧ y.checkpoint = y.q * x.index ∧
    0 ≤ y.trading ∧ 0 ≤ y.funding ∧ 0 ≤ due x ∧
    claim y x.price x.index = claim x.leg x.price x.index + due x := by
  simp only [settled, claim, due, pending, true_and]
  omega

def debt (xs : List Row) : Int := (xs.map due).sum

theorem nonnegative (xs : List Row) : 0 ≤ debt xs := by
  induction xs with
  | nil => simp [debt]
  | cons x xs ih =>
    have hd : 0 ≤ due x := Int.le_max_left _ _
    rw [show debt (x :: xs) = due x + debt xs by simp [debt]]
    omega

structure Collection where
  market : UInt32
  position : Leg
  atoms : Int
  pool : Int
  dust : Int

/-- The prefix is in ticks. A market can receive a positive credit even
when the additional whole-atom charge is zero. -/
def distribute (total spent : Int) : List Row → List Collection
  | [] => []
  | x :: xs =>
    let next := spent + due x
    let charge := Cash.atoms next - Cash.atoms spent
    let dust := if 0 < due x ∧ next = total then Cash.atoms total * unit - total else 0
    ⟨x.market, settled x, charge, due x, dust⟩ :: distribute total next xs

theorem exactAllocation (xs : List Row) (spent : Int) :
    let total := spent + debt xs
    let rows := distribute total spent xs
    (rows.map Collection.market) = xs.map Row.market ∧
    (rows.map Collection.position) = xs.map settled ∧
    (rows.map Collection.pool) = xs.map due ∧
    (rows.map Collection.atoms).sum = Cash.atoms total - Cash.atoms spent ∧
    (rows.map Collection.dust).sum =
      if 0 < debt xs then Cash.atoms total * unit - total else 0 := by
  induction xs generalizing spent with
  | nil => simp [distribute, debt]
  | cons x xs ih =>
    have hd : 0 ≤ due x := Int.le_max_left _ _
    have ht := nonnegative xs
    have he : debt (x :: xs) = due x + debt xs := by simp [debt]
    have hi := ih (spent + due x)
    simp only [he, ← Int.add_assoc, distribute, List.map_cons, List.sum_cons, List.cons.injEq,
      true_and]
    simp only at hi
    obtain ⟨a,b,c,d,e⟩ := hi
    rw [a,b,c,d,e]
    simp only [true_and]
    constructor
    · omega
    · split <;> split <;> split <;> omega

def collections (xs : List Row) := distribute (debt xs) 0 xs

theorem reconciled (xs : List Row) :
    let rows := collections xs
    let charged := (rows.map Collection.atoms).sum
    let dust := (rows.map Collection.dust).sum
    charged = Cash.atoms (debt xs) ∧ 0 ≤ dust ∧ dust < unit ∧
    charged * unit = (rows.map Collection.pool).sum + dust := by
  have h := exactAllocation xs 0
  simp only [Int.zero_add] at h
  obtain ⟨_, _, hp, ha, hd⟩ := h
  simp only [collections, hp, ha, hd]
  have := nonnegative xs
  unfold debt at *
  split <;> simp only [Cash.atoms, Cash.scale, unit] <;> omega

def requirement (x : Row) : Int := (x.leg.q.natAbs : Int) * x.price * x.initial

def initial (xs : List Row) : Int :=
  ((xs.map requirement).sum + 10000 * unit - 1) / (10000 * unit)

def claims (xs : List Row) := xs.map (fun x => claim (settled x) x.price x.index)

def sorted : List Row → Bool
  | [] | [_] => true
  | a :: b :: rest => a.market < b.market && sorted (b :: rest)

theorem sorted_iff (xs : List Row) :
    sorted xs = true ↔ xs.Pairwise (fun x y => x.market < y.market) := by
  induction xs with
  | nil => simp [sorted]
  | cons a xs ih =>
    cases xs with
    | nil => simp [sorted]
    | cons b rest =>
      rw [sorted, Bool.and_eq_true, decide_eq_true_eq, ih]
      conv => rhs; rw [List.pairwise_cons]
      simp only [List.mem_cons, forall_eq_or_imp]
      constructor
      · rintro ⟨hab, hp⟩
        refine ⟨⟨hab, ?_⟩, hp⟩
        intro x hx
        exact UInt32.lt_trans hab ((List.pairwise_cons.mp hp).1 x hx)
      · exact fun h => ⟨h.1.1, h.2⟩

def plan (cash held amount : Int) (xs : List Row) : Option (Int × List Collection) :=
  let available := cash - Cash.atoms (debt xs)
  if cash ≤ Cash.cap && 0 ≤ held && 0 < amount && xs.length ≤ 16 &&
      sorted xs && xs.all valid && amount ≤ available - held &&
      initial xs * unit ≤ (available - amount - held) * unit + losses (claims xs) then
    some (available, collections xs)
  else none

/-- The maximum whole-atom spend takes the floor after summing all negative
claims. Positive claims on other markets cannot finance a withdrawal. -/
def capacity (cash held : Int) (xs : List Row) :=
  cash - held - Cash.atoms (debt xs) - initial xs + losses (claims xs) / unit

theorem marginNonnegative {xs : List Row} (h : ∀ x ∈ xs, valid x = true) : 0 ≤ initial xs := by
  have hn : 0 ≤ (xs.map requirement).sum := by
    induction xs with
    | nil => simp
    | cons x xs ih =>
      have hx := h x (by simp)
      have ht := ih (fun y hy => h y (by simp [hy]))
      simp only [valid, Bool.and_eq_true, decide_eq_true_eq, quantum] at hx
      have hp : 0 ≤ x.price := by omega
      have hi : 0 ≤ x.initial := by omega
      rw [List.map_cons, List.sum_cons]
      exact Int.add_nonneg (Int.mul_nonneg (Int.mul_nonneg (by omega) hp) hi) ht
  unfold initial unit
  omega

theorem admission {cash held amount available : Int} {xs : List Row} {rows : List Collection} :
    plan cash held amount xs = some (available, rows) ↔
      cash ≤ Cash.cap ∧ 0 ≤ held ∧ 0 < amount ∧ xs.length ≤ 16 ∧
      xs.Pairwise (fun x y => x.market < y.market) ∧ (∀ x ∈ xs, valid x = true) ∧
      amount ≤ capacity cash held xs ∧ available = cash - Cash.atoms (debt xs) ∧
      rows = collections xs := by
  simp only [plan, Bool.and_eq_true, decide_eq_true_eq, sorted_iff, List.all_eq_true,
    capacity, unit]
  split
  · rename_i g
    simp only [Option.some.injEq, Prod.mk.injEq]
    constructor
    · intro h
      obtain ⟨⟨⟨⟨⟨⟨⟨hc,hr⟩,ha⟩,hl⟩,ho⟩,hv⟩,_⟩,_⟩ := g
      exact ⟨hc,hr,ha,hl,ho,hv,by omega,h.1.symm,h.2.symm⟩
    · rintro ⟨_,_,_,_,_,_,_,he,hr⟩
      exact ⟨he.symm, hr.symm⟩
  · rename_i g
    simp only [reduceCtorEq, false_iff]
    rintro ⟨hc,hr,ha,hl,ho,hv,hcapa,_,_⟩
    have hm := marginNonnegative hv
    have he := (fundingBound (claims xs)).1
    exact g ⟨⟨⟨⟨⟨⟨⟨hc,hr⟩,ha⟩,hl⟩,ho⟩,hv⟩,by omega⟩,by omega⟩

theorem funded {cash held amount available : Int} {xs : List Row} {rows : List Collection}
    (h : plan cash held amount xs = some (available, rows)) :
    held + amount ≤ available ∧
    initial xs * unit ≤ (available - amount) * unit + (claims xs).sum ∧
    available + (rows.map Collection.atoms).sum = cash := by
  obtain ⟨_,hr,_,_,_,hv,hcap,eq,rfl⟩ := admission.mp h
  have hm := marginNonnegative hv
  have he := fundingBound (claims xs)
  have hd := (reconciled xs).1
  unfold capacity unit at *
  omega

end Venue.Portfolio
