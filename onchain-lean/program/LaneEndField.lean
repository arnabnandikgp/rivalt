import LaneEndHost

namespace Program.LaneEndField
open Venue Wire CashAccounts CashWire
open LaneEndRule LaneEndWire
open Governance (asBytes field)
open FirmRule (Env)
open LaneEndMoney (credit)

variable {a : Raw} {i j n k v : Nat} {y : State}

theorem len (fit : i+n ≤ a.data.length) : (set a i n v).data.length = a.data.length :=
  (overwrite _ _ _ (by rw [width];exact fit)).1

theorem store (fit : i+n ≤ a.data.length) (bound : v < 256^n) :
    read (set a i n v).data i n = v := read_put _ i n v fit bound

theorem same (fit : i+n ≤ a.data.length) (apart : j+k ≤ i ∨ i+n ≤ j) :
    read (set a i n v).data j k = read a.data j k :=
  disjointPut _ _ _ _ _ (by rw [width];exact fit) (by rw [width];exact apart)

theorem fixed (size : a.data.length = 157) (before : 53 ≤ i) (after : i+n ≤ 129)
    (y : State) : read (writePos a y).data i n = read a.data i n := by
  have h : 44+1 ≤ a.data.length := by omega
  have c : 45+8 ≤ (set a 44 1 (if y.closed then 1 else 0)).data.length := by rw [len h];omega
  have p : 129+8 ≤ (set (set a 44 1 (if y.closed then 1 else 0)) 45 8 y.money.lane).data.length := by
    rw [len c,len h];omega
  rw [writePos,same (by rw [len p,len c,len h];omega) (.inl (by omega)),
    same p (.inl after),same c (.inr before),same h (.inr (by omega))]

theorem claims (size : a.data.length = 157) (y : State) :
    RiskWire.signed (writePos a y).data 97 16 = RiskWire.signed a.data 97 16 ∧
    RiskWire.signed (writePos a y).data 113 16 = RiskWire.signed a.data 113 16 ∧
    read (writePos a y).data 53 4 = read a.data 53 4 ∧
    (writePos a y).account = a.account := by
  simp only [RiskWire.signed,fixed (i := 97) (n := 16) size (by decide) (by decide),
    fixed (i := 113) (n := 16) size (by decide) (by decide),
    fixed (i := 53) (n := 4) size (by decide) (by decide)]
  exact ⟨trivial,trivial,trivial,rfl⟩

theorem cleared (size : a.data.length = 157) (cash : y.money.lane = 0)
    (fraction : y.money.fraction = 0) :
    (writePos a y).data.length = 157 ∧ read (writePos a y).data 45 8 = 0 ∧
    read (writePos a y).data 149 8 = 0 ∧ byte (writePos a y) 44 = (if y.closed then 1 else 0) := by
  have h : 44+1 ≤ a.data.length := by omega
  have c : 45+8 ≤ (set a 44 1 (if y.closed then 1 else 0)).data.length := by rw [len h];omega
  have p : 129+8 ≤ (set (set a 44 1 (if y.closed then 1 else 0)) 45 8 y.money.lane).data.length := by
    rw [len c,len h];omega
  have f : 149+8 ≤
      (set (set (set a 44 1 (if y.closed then 1 else 0)) 45 8 y.money.lane) 129 8 y.generation).data.length :=
    by rw [len p,len c,len h];omega
  unfold writePos
  refine ⟨by rw [len f,len p,len c,len h,size],?_,?_,?_⟩
  · rw [same f (.inl (by decide)),same p (.inl (by decide)),store c (by rw [cash];decide),cash]
  · rw [store f (by rw [fraction];decide),fraction]
  · rw [byte,same f (.inl (by decide)),same p (.inl (by decide)),same c (.inl (by decide)),
      store h (by split <;> decide)]
    cases y.closed <;> rfl

end Program.LaneEndField
