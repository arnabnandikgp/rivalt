import BankReleaseOrder

namespace Program.BankReleaseStore
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseWitness
open BankReleaseSigned (Service Receipt)
open Portfolio (due)
open scoped Classical
variable {left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {mode : ReleaseBranch.Mode} {change : Venue.Tick.Change} {out : Cross.Stage}
    {seq rev : Ptr} {cashOut raw : Raw}

open TickPath (Site)
variable {name : Key}

open TickPath (source final middle)
open BankReleasePreserved (table retained)
open BankReleaseOrder (namesOf)

def Fits (r q : Raw) := q.data.length = r.data.length ∧ {r with data := q.data} = q

theorem pageSizes (a b : Site) (sa : a.raw.data.length = 4393) (sb : b.raw.data.length = 4393)
    (ia : a.loc.offset < 64) (ib : b.loc.offset < 64) (same : a.p = b.p → a.raw = b.raw)
    (c d : Venue.Tick.Cell) : Fits a.raw (source a b c d) ∧ Fits b.raw (final a b c d) := by
  have first := (TickRevisit.sizes sa ia c).2.2
  by_cases eq : a.p = b.p
  · have second := (TickRevisit.sizes first ib d).2.2
    unfold source final middle
    rw [ite_eq_left eq,ite_eq_left eq,← same eq]
    exact ⟨⟨second.trans sa.symm,rfl⟩,⟨second.trans sa.symm,rfl⟩⟩
  · unfold source final middle
    rw [ite_eq_right eq,ite_eq_right eq]
    exact ⟨⟨first.trans sa.symm,rfl⟩,⟨(TickRevisit.sizes sb ib d).2.2.trans sb.symm,rfl⟩⟩

theorem poolSize (sz : raw.data.length = 88) (v : Portfolio.Row) (k : Ptr) :
    (CollectShardHost.updated raw (ReleasePayment.credit v) k).length = raw.data.length :=
  (overwrite _ _ 48 (by simp [Wire.width,sz])).1


variable (h : Service s p xs len e keys addr)
    (eff : Receipt s post p xs len e keys addr v left right mode change out seq rev cashOut)
include h eff

theorem distinct : (namesOf (witnesses s p xs)).Nodup :=
  BankReleaseWitness.unique h.canonical eff.admitted.1.2.2.1 (h.data eff.admitted.1.2.2.1)
    eff.admitted.1.1.1

theorem hit (lo : 7 ≤ i) (hi : i < xs.length) :
    RiskWire.lookup (witnesses s p xs) (keys i) = some (BankTable.record s p xs i) := by
  have key : (BankTable.record s p xs i).account.key = keys i :=
    h.canonical.named _ hi ((table h eff).original _ hi)
  rw [← key]
  apply BankReleaseOrder.present (distinct h eff)
  apply List.mem_map.mpr
  exact ⟨i,List.mem_range'.mpr ⟨i-7,by omega,by simp;omega⟩,rfl⟩

theorem stored {q : Raw} (lo : 7 ≤ i) (hi : i < xs.length) (eq : keys i = name)
    (sel : RiskWire.lookup (witnesses s p xs) name = some raw)
    (get : RiskWire.lookup out.remaining name = some q)
    (bytes : BytesAt post (BankReleaseLocator.ptr p xs keys name) q.data)
    (ok : Fits raw q) :
    RiskWire.lookup out.remaining (keys i) = some (BankTable.record post p xs i) := by
  rw [← eq] at sel bytes get
  rw [BankReleaseLocator.identity eff.admitted.1.2.2.1 lo hi] at bytes
  have row := Option.some.inj ((hit h eff lo hi).symm.trans sel)
  subst raw
  rw [BankCashImage.updated (s := s) bytes (ok.1.trans BankTable.size),ok.2,get]

end Program.BankReleaseStore
