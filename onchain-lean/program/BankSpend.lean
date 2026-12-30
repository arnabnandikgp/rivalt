import BankMoveArgs

namespace Program.BankSpend
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open AttachmentRisk Portfolio Rivalt.Risk BankFlat
variable {book : Book} {m c post : Raw} {src dst n : UInt64}

/- The source can have cash and live children. Only obligations on this
record matter. No mark or funding index is needed when each leg is zero. -/
theorem leg (clear : OwnerContract.Clear m) (x : Row) (member : x ∈ AttachmentRisk.rows book m) :
    x.leg = ⟨0,0,0,0,0⟩ := by
  obtain ⟨k,hk,rfl⟩ := List.mem_iff_getElem.mp member
  have bound : k < read m.data 150 4 := by
    simpa only [AttachmentRisk.rows,Membership.slots,List.length_map,List.length_range] using hk
  obtain ⟨q,b,c,l,f,_⟩ := ((OwnerFrame.everySlot m).mp clear).2.2 _ bound
  rw [(rowAt book m k hk).2]
  simp only [RiskWire.readLeg,zero q,zero b,zero c,zero l,zero f]

theorem markets (clear : OwnerContract.Clear m) (book : Book) (mid : UInt32) :
    total book m mid lots = 0 ∧ total book m mid marked = 0 ∧ total book m mid contribution = 0 := by
  have all := leg (book := book) clear
  exact ⟨sum (inMarket mid lots) (by intro x h;simp [inMarket,lots,h]) all,
    sum (inMarket mid marked) (by intro x h;simp [inMarket,marked,claim,h]) all,
    sum (inMarket mid contribution) (by intro x h;simp [inMarket,contribution,health,claim,h]) all⟩

theorem flat (clear : OwnerContract.Clear m) (book : Book) :
    capacity (word m 83).toNat (word m 91).toNat (AttachmentRisk.rows book m) = (word m 83).toNat := by
  have all := leg (book := book) clear
  have paid := sum due (by intro x h;simp [due,pending,h]) all
  have margin := sum requirement (by intro x h;simp [requirement,h]) all
  have neg := sum (fun x => min (claim (settled x) x.price x.index) 0)
    (by intro x h;simp [claim,settled,pending,h]) all
  simp only [capacity,clear.1,debt,initial,claims,lossesSum,List.map_map,
    Function.comp_def,paid,margin,neg]
  simp [show Rivalt.Cash.atoms 0 = 0 by decide,unit]

def funded (src dst n : UInt64) :=
  0 < n.toNat ∧ n.toNat ≤ src.toNat ∧ src.toNat ≤ 1000000000000000 ∧
  dst.toNat + n.toNat ≤ 1000000000000000

theorem fits : funded src dst n ↔ ∃ l t, OwnerContract.Paid src dst n l t := by
  constructor
  · rintro ⟨nz,avail,cap,limit⟩
    refine ⟨UInt64.ofNat (src.toNat-n.toNat),UInt64.ofNat (dst.toNat+n.toNat),nz,cap,?_⟩
    rw [UInt64.toNat_ofNat',UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]
    omega
  rintro ⟨_,_,nz,cap,sub,add,limit⟩
  exact ⟨nz,by omega,cap,by omega⟩

def framed (before after : Raw) :=
  ∀ j n, (j+n ≤ 83 ∨ 91 ≤ j) → (j+n ≤ 101 ∨ 109 ≤ j) →
    read after.data j n = read before.data j n

theorem frame (x seq : UInt64) (ms : m.data.length = 1698) :
    framed m (Venue.Owner.withWord (Venue.Owner.withWord m 83 x) 101 seq) := by
  intro j n cash revision
  have size := length64 m.data 83 x (by omega)
  simp only [Venue.Owner.withWord,disjoint64 _ _ _ (by omega : 101+8 ≤ (write64 m.data 83 x).length)
    j n revision, disjoint64 _ _ _ (by omega : 83+8 ≤ m.data.length) j n cash]

theorem staysClear (h : framed m post) (clear : OwnerContract.Clear m) : OwnerContract.Clear post := by
  have count := h 150 4 (by decide) (by decide)
  unfold OwnerContract.Clear word
  rw [count,h 91 8 (by decide) (by decide),h (154+96*read m.data 150 4) 8 (by omega) (by omega)]
  refine ⟨clear.1,clear.2.1,?_⟩
  intro i hi
  rw [h _ 72 (by omega) (by omega),h _ 12 (by omega) (by omega)]
  exact clear.2.2 i hi

end Program.BankSpend
