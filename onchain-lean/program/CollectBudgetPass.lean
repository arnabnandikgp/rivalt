import CollectPass

namespace Program.CollectBudgetPass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix

/-! The admission inputs are now read from the serialized margin
after the scan. No supplied aggregate totals are needed beyond zero
initialization. -/
def budget (ctx p amount : Ptr) : SolanaM Ptr := do
  Collect.admit ctx (← loadU64 p 83) (← loadU64 p 91) amount

def evaluate (b : Book) (rows : List Row) (amount : Ptr) :=
  Portfolio.plan (word b.m 83).toNat (word b.m 91).toNat amount.toNat rows

def first (ctx p amount count : Ptr) : SolanaM Ptr := do
  CollectPass.plan ctx p count
  budget ctx p amount

def Allowed (b : Book) (n : Nat) (amount : Ptr) (rows : List Row) (a : Int)
    (payments : List Collection) :=
  Parsed b n rows ∧ evaluate b rows amount = some (a,payments)

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {base : SvmState} {amount count available : Ptr}
    {a : Int} {payments : List Collection}

theorem prefixOf (ok : Allowed b n amount rows a payments) : Prefix b n rows := by
  have terms := Portfolio.admission.mp ok.2
  exact ⟨ok.1,terms.2.2.2.2.1,terms.2.2.2.2.2.1⟩

theorem decision (cap : i ≤ 16) (pre : Prefix b i rows) (mem : Memory b base s i rows)
    (amount : Ptr) :
    budget b.ctx b.p amount s = match evaluate b rows amount with
      | none => .err 6012 s
      | some (balance,_) => .ok (UInt64.ofNat balance.toNat) s := by
  have bound := pre.parsed.size
  have totals := CollectPortfolio.admission (by omega) pre.sorted pre.valid mem.sums
  have len := mem.site.size
  have cash : s.readU64 (b.p+83) = word b.m 83 := OwnerRead.wordAt mem.site.margin 83 (by omega)
  have held : s.readU64 (b.p+91) = word b.m 91 := OwnerRead.wordAt mem.site.margin 91 (by omega)
  simp only [budget,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,cash,held]
  exact CollectAdmission.decision totals _ _ _

theorem complete (h : Initial b base count.toNat)
    (ok : Allowed b count.toNat amount rows a payments) :
    ∃ t, first b.ctx b.p amount count base = .ok (UInt64.ofNat a.toNat) t ∧
      Memory b base t count.toNat rows := by
  have pass := CollectPass.checked h
  have pre := prefixOf ok
  obtain ⟨t,hit⟩ := pass.complete ⟨_,pre⟩
  obtain ⟨_,earlier,p,mem⟩ := pass.committed hit
  have eq := pre.unique p.parsed
  subst earlier
  refine ⟨t,?_,mem⟩
  rw [first,CollectSequence.bind hit,decision h.cap pre mem,ok.2]

theorem committed (h : Initial b base count.toNat)
    (ok : first b.ctx b.p amount count base = .ok available t) :
    ∃ rows a payments, Allowed b count.toNat amount rows a payments ∧
      available = UInt64.ofNat a.toNat ∧ Memory b base t count.toNat rows := by
  rw [first,bind_ok_iff] at ok
  obtain ⟨_,u,hit,rest⟩ := ok
  obtain ⟨_,rows,pre,mem⟩ := (CollectPass.checked h).committed hit
  rw [decision h.cap pre mem] at rest
  cases eq : evaluate b rows amount with
  | none => rw [eq] at rest;contradiction
  | some pair =>
    obtain ⟨a,payments⟩ := pair
    rw [eq] at rest
    cases rest
    exact ⟨rows,a,payments,⟨pre.parsed,eq⟩,rfl,mem⟩

end Program.CollectBudgetPass
