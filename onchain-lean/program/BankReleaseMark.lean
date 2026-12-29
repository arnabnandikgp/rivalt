import BankReleaseRecord

namespace Program.BankReleaseMark
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness
open BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive BankReleaseFunded
open BankReleaseReady (planAt Members)
open BankReleaseLocator (ledger)
open TickMemberRead
open TickPath (Site)
open TickOldCell (saved)
open TickLocationImage (locationBytes)
open BankReleaseLive (location)
open scoped Classical
variable {ctx left right rec member acc oldAcc ptr : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {z fin mid dst : SvmState} {tail : List Raw} {visits : List Key}
    {priorKey page : Key} {raw oldRaw : Raw} {loc : Venue.Tick.Location}

open BankReleasePageSlot

open BankReleasePointers
open TickDirectory (Resolved)
variable {src dest : Site} {risk : Raw} {shard : Nat}

open BankReleaseDirectory (originSite destinationSite)
open BankReleaseLocation (Matches)

open WideMemory (value)
variable {cash fraction : Ptr} {leg : Rivalt.Risk.Leg} {mbr : Venue.Tick.Member}

structure Mark (s : SvmState) (m : Ptr) (loc : Venue.Tick.Location)
    (x : Venue.Tick.Member) : Prop where
  data : BytesAt s m (locationBytes loc)
  fields : TickMemberActive.Fields s m x
  whole : ((s.readU64 (m+75)).toNat : Int) = x.cash/Portfolio.unit
  limits : TickDelta.Limits x

theorem copy (mark : Mark s member loc mbr) (room : member.toNat+83 ≤ 2^64)
    (same : ∀ j : Ptr, member.toNat ≤ j.toNat → j.toNat < member.toNat+83 →
      (j.toNat < member.toNat+19 ∨ member.toNat+27 ≤ j.toNat) → t.mem j = s.mem j) :
    Mark t member loc mbr := by
  have wide (i : Ptr) (a : 27 ≤ i.toNat) (b : i.toNat ≤ 59) :
      value t (member+i) = value s (member+i) := by
    have pos : (member+i).toNat = member.toNat+i.toNat := u64_add_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega) (fun j ge lt => same j (by omega) (by omega) (.inr (by omega)))
  have pos : (member+75).toNat = member.toNat+75 := u64_add_ofNat_toNat_noWrap (k := 75) (by omega)
  have read : t.readU64 (member+75) = s.readU64 (member+75) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same j (by omega) (by omega) (.inr (by omega)))
  refine ⟨FundEvent.move mark.data ?_,⟨(wide 27 (by decide) (by decide)).trans mark.fields.qty,
    (wide 43 (by decide) (by decide)).trans mark.fields.weight,
    (wide 59 (by decide) (by decide)).trans mark.fields.cash⟩,by rw [read];exact mark.whole,mark.limits⟩
  intro j ge lt
  rw [TickLocationImage.length] at lt
  exact same j ge (by omega) (.inl lt)

theorem limits (ok : TickMemberFunds.allowed cash fraction) (bound : TickMemberWeight.small leg)
    (active : leg.q ≠ 0) (size : leg.q.natAbs ≤ 10^8) :
    TickDelta.Limits (TickMemberWeight.member leg cash fraction) ∧
      (cash.toNat : Int) = (TickMemberWeight.member leg cash fraction).cash / Portfolio.unit := by
  obtain ⟨frac,amt⟩ := ok
  obtain ⟨_,_,_,_⟩ := bound
  unfold TickMemberFunds.funds at amt
  refine ⟨⟨active,size,?_,?_⟩,?_⟩ <;>
    simp only [TickMemberWeight.member,Venue.Tick.contribution,Portfolio.unit] <;> omega

variable {depth : Nat}

theorem afterLookup (im : Mark s member loc mbr)
    (eff : CollectView.Effect s t ctx depth) (low : s.stackSp.toNat ≤ ctx.toNat)
    (lo : ctx.toNat+40 ≤ member.toNat) (hi : member.toNat+83 ≤ ptr.toNat)
    (endAt : ptr.toNat+8 ≤ 2^64) (q : Ptr) :
    Mark (t.writeU64 ptr q) member loc mbr := by
  apply copy im (by omega)
  intro j ge lt _
  exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
    (eff.keep j (by omega) (.inr (by omega)))

theorem real (mark : Mark s member loc mbr) (data : BytesAt s ptr raw.data)
    (sz : raw.data.length = 4393) (stack : 224 ≤ s.stackSp.toNat) (low : s.stackSp.toNat ≤ member.toNat)
    (sep : member.toNat+83 ≤ ptr.toNat) (off : loc.offset < 64) :
    TickBody.Input s ptr member loc.offset raw mbr :=
  ⟨data,sz,stack,low,sep,off,(TickPriorPage.read mark.data).2.2,mark.fields,mark.whole,mark.limits⟩

end Program.BankReleaseMark
