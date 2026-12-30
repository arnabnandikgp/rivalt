import BankReleaseStore

namespace Program.BankReleaseResults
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

open BankReleasePreserved (table retained touched writes)
open BankReleaseOrder (namesOf)
open BankReleaseStore
variable {oldRaw : Raw} {name : Key}

theorem unvisited (miss : ¬ touched mode name) : name ∉ ReleaseReorder.names mode := by
  cases mode with
  | inactive => simp [ReleaseReorder.names]
  | indexed a b k =>
    simp only [touched,not_or] at miss
    rw [ReleaseReorder.names]
    split <;> simp [miss.1,miss.2]


variable (h : Service s p xs len e keys addr)
    (eff : Receipt s post p xs len e keys addr v left right mode change out seq rev cashOut)
include h eff

theorem same (sel : RiskWire.lookup (witnesses s p xs) oldRaw.account.key = some oldRaw)
    (get : RiskWire.lookup (witnesses s p xs) raw.account.key = some raw)
    (eq : BankReleaseLocator.ptr p xs keys oldRaw.account.key =
      BankReleaseLocator.ptr p xs keys raw.account.key) : oldRaw = raw := by
  have dist := eff.admitted.1.2.2.1
  obtain ⟨i,lo,hi,one,r⟩ := BankReleaseLookup.index h.canonical dist sel
  obtain ⟨j,lo',hi',two,q⟩ := BankReleaseLookup.index h.canonical dist get
  rw [← one,← two,BankReleaseLocator.identity dist lo hi,
    BankReleaseLocator.identity dist lo' hi'] at eq
  have tab := table h eff
  have sizeA := (BankTable.bound tab hi).data
  have sizeB := (BankTable.bound tab hi').data
  rw [eq] at sizeA
  have pos := sizeA.symm.trans sizeB
  suffices i = j by subst j;exact r.symm.trans q
  rcases Nat.lt_trichotomy i j with lt|same|gt
  · have bound := BankRegion.ends tab hi lt (Nat.le_of_lt hi')
    rw [BankRegion.offset tab hi] at bound
    exact False.elim (by omega)
  · exact same
  · have bound := BankRegion.ends tab hi' gt (Nat.le_of_lt hi)
    rw [BankRegion.offset tab hi'] at bound
    exact False.elim (by omega)

theorem pages (lo : 7 ≤ i) (hi : i < xs.length) (edit : touched mode (keys i)) :
    RiskWire.lookup out.remaining (keys i) = some (BankTable.record post p xs i) := by
  rcases eff.sites with ⟨_,rfl⟩|⟨_,oldRaw,raw,rfl,c⟩
  · exact False.elim edit
  obtain ⟨a,b,first,second,one,two,_⟩ := eff.pages
  have fits := pageSizes _ _ c.old.size c.dest.size c.old.off c.dest.off
    (same h eff c.old.lookup c.dest.lookup) a b
  rcases edit with eq|eq
  · exact stored h eff lo hi eq c.old.lookup first one fits.1
  · exact stored h eff lo hi eq c.dest.lookup second two fits.2

theorem lookup (lo : 7 ≤ i) (hi : i < xs.length) :
    RiskWire.lookup out.remaining (keys i) = some (BankTable.record post p xs i) := by
  have ready := eff.admitted.1
  by_cases page : touched mode (keys i)
  · exact pages h eff lo hi page
  by_cases charge : 0 < due v ∧ keys i = addr.settlement
  · have pool := eff.pool
    rw [BankReleasePoolWrite.Pool,ite_eq_right (show due v ≠ 0 by omega)] at pool
    obtain ⟨r,k,sel,get,bytes⟩ := pool
    have sz := BankReleaseLookup.width h.canonical ready.2.2.1 (h.header ready).settlement sel
    exact stored h eff lo hi charge.2 sel get bytes ⟨poolSize sz v k,rfl⟩
  have fixed := (retained h eff).sameRecord i hi (by
    simp [writes,page,charge,show i ≠ 2 by omega,show i ≠ 3 by omega,show i ≠ 5 by omega,show i ≠ 6 by omega])
  change BankTable.record post p xs i = BankTable.record s p xs i at fixed
  rw [fixed,← hit h eff lo hi]
  by_cases eq : keys i = addr.settlement
  · have zero : due v = 0 := by
      have nonneg : 0 ≤ due v := Int.le_max_left _ _
      have no : ¬ 0 < due v := fun pos => charge ⟨pos,eq⟩
      omega
    have pool := eff.pool
    rw [BankReleasePoolWrite.Pool,ite_eq_left zero] at pool
    rw [eq]
    exact pool
  · exact eff.other _ eq (unvisited page)

theorem tailRead : witnesses post p xs = out.remaining := by
  have ordered := (BankReleaseOrder.ordering eff).1
  have uniq : (namesOf out.remaining).Nodup := ordered.symm ▸ distinct h eff
  refine BankReleaseOrder.read ordered uniq (fun _ mem => mem) ?_
  intro i lo top
  have hi : i < xs.length := by omega
  have eq : (BankTable.record s p xs i).account.key = keys i :=
    h.canonical.named _ hi ((table h eff).original _ hi)
  rw [eq]
  exact lookup h eff lo hi

end Program.BankReleaseResults
