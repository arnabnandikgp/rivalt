import BankCurrent
import Venue.AttachmentRisk

namespace Program.BankFlat
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

open AttachmentRisk Portfolio Rivalt.Risk
variable {book : Book} {rows : List Row}

theorem zero {data : Bytes} (h : read data i n = 0) : RiskWire.signed data i n = 0 := by
  rw [RiskWire.signed,h,ite_eq_left (by have : 0 < 256^n := Nat.pow_pos (by decide);omega)]
  rfl

theorem leg (clear : BankPolicy.empty m) (x : Row) (member : x ∈ AttachmentRisk.rows book m) :
    x.leg = ⟨0,0,0,0,0⟩ := by
  obtain ⟨k,hk,rfl⟩ := List.mem_iff_getElem.mp member
  have bound : k < read m.data 150 4 := by
    simpa only [AttachmentRisk.rows,Membership.slots,List.length_map,List.length_range] using hk
  obtain ⟨q,b,c,l,f,_⟩ := clear.2.2.2.2.2 _ bound
  rw [(rowAt book m k hk).2]
  simp only [RiskWire.readLeg,zero q,zero b,zero c,zero l,zero f]

theorem sum (f : Row → Int) (neutral : ∀ x, x.leg = ⟨0,0,0,0,0⟩ → f x = 0)
    (empty : ∀ x ∈ rows, x.leg = ⟨0,0,0,0,0⟩) : (rows.map f).sum = 0 := by
  induction rows with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.forall_mem_cons] at empty
    rw [List.map_cons,List.sum_cons,neutral x empty.1,ih empty.2,Int.add_zero]

theorem markets (clear : BankPolicy.empty m) (book : Book) (mid : UInt32) :
    total book m mid lots = 0 ∧ total book m mid marked = 0 ∧ total book m mid contribution = 0 := by
  have all := leg (book := book) clear
  exact ⟨sum (inMarket mid lots) (by intro x h;simp [inMarket,lots,h]) all,
    sum (inMarket mid marked) (by intro x h;simp [inMarket,marked,claim,h]) all,
    sum (inMarket mid contribution) (by intro x h;simp [inMarket,contribution,health,claim,h]) all⟩

theorem flat (clear : BankPolicy.empty m) (book : Book) :
    capacity (word m 83).toNat (word m 91).toNat (AttachmentRisk.rows book m) = 0 := by
  have all := leg (book := book) clear
  have paid := sum due (by intro x h;simp [due,pending,h]) all
  have margin := sum requirement (by intro x h;simp [requirement,h]) all
  have neg := sum (fun x => min (claim (settled x) x.price x.index) 0)
    (by intro x h;simp [claim,settled,pending,h]) all
  simp only [capacity,clear.2.1,clear.2.2.2.1,debt,initial,claims,lossesSum,List.map_map,
    Function.comp_def,paid,margin,neg]
  decide

end Program.BankFlat
