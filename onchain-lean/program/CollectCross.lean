import CollectBudgetPass

namespace Program.CollectCross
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
open CollectBudgetPass

/-! The first pass ends at the last refusal before visiting any pool.
The second pass remains a separate obligation. -/
def check (p count : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 p 78) == 1 && (← loadU8 p 79) == 0 && count <= 16) 6006

def pay (ctx p l count available : Ptr) : SolanaM Unit := do
  let slot := p+154
  let row := ctx+160
  Collect.apply4 ctx slot row l count
  if count > 4 then Collect.apply4 ctx (slot+384) (row+320) l (count-4)
  if count > 8 then Collect.apply4 ctx (slot+768) (row+640) l (count-8)
  if count > 12 then Collect.apply4 ctx (slot+1152) (row+960) l (count-12)
  Collect.finish ctx
  storeU64 p 83 available

def scan (ctx p amount count : Ptr) (endPass : Ptr → SolanaM Unit) : SolanaM Unit := do
  let slot := p+154
  let row := ctx+160
  Collect.plan4 ctx slot row count 0
  Collect.plan4 ctx (slot+384) (row+320) count 4
  Collect.plan4 ctx (slot+768) (row+640) count 8
  Collect.plan4 ctx (slot+1152) (row+960) count 12
  let available ← Collect.admit ctx (← loadU64 p 83) (← loadU64 p 91) amount
  endPass available

theorem staged (ctx p amount count : Ptr) (endPass : Ptr → SolanaM Unit) :
    scan ctx p amount count endPass = (first ctx p amount count >>= endPass) := by
  simp only [scan,CollectBudgetPass.first,CollectPass.plan,CollectBudgetPass.budget,GovernRole.assoc]

def guarded (p count : Ptr) (next : SolanaM Unit) : SolanaM Unit := do
  SolanaM.require ((← loadU8 p 78) == 1 && (← loadU8 p 79) == 0 && count <= 16) 6006
  next

theorem guardedEq (p count : Ptr) (next : SolanaM Unit) :
    guarded p count next = (check p count >>= fun _ => next) := by
  simp only [guarded,check,GovernRole.assoc]

theorem split (ctx p l amount count : Ptr) :
    Collect.cross ctx p l amount count =
    (check p count >>= fun _ => first ctx p amount count >>= pay ctx p l count) := by
  rw [← staged,← guardedEq]
  unfold Collect.cross guarded scan pay
  rfl

def CrossMargin (m : Raw) := byte m 78 = 1 ∧ byte m 79 = 0

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {base : SvmState} {l amount count : Ptr}

theorem checked (h : Initial b base count.toNat) (t : SvmState) :
    check b.p count base = .ok () t ↔ CrossMargin b.m ∧ t = base := by
  have len := h.site.size
  have flag : base.mem (b.p+78) = byte b.m 78 := AccountImage.asByte h.site.margin 78 (by omega)
  have empty : base.mem (b.p+79) = byte b.m 79 := AccountImage.asByte h.site.margin 79 (by omega)
  have cap : count ≤ 16 := UInt64.le_iff_toNat_le.mpr h.cap
  simp [check,CrossMargin,bind_ok_iff,require_ok_iff,flag,cap]
  grind

theorem committed (h : Initial b base count.toNat)
    (success : Collect.cross b.ctx b.p l amount count base = .ok () y) :
    CrossMargin b.m ∧ ∃ rows a payments t,
      Allowed b count.toNat amount rows a payments ∧ Memory b base t count.toNat rows ∧
      pay b.ctx b.p l count (UInt64.ofNat a.toNat) t = .ok () y := by
  rw [split,bind_ok_iff] at success
  obtain ⟨_,u,firstOp,rest⟩ := success
  obtain ⟨mode,rfl⟩ := (checked h u).mp firstOp
  rw [bind_ok_iff] at rest
  obtain ⟨available,t,pass,last⟩ := rest
  obtain ⟨rows,a,cs,allowed,rfl,mem⟩ := CollectBudgetPass.committed h pass
  exact ⟨mode,rows,a,cs,t,allowed,mem,last⟩

theorem complete (h : Initial b base count.toNat) (mode : CrossMargin b.m)
    {a : Int} {payments : List Collection}
    (allowed : Allowed b count.toNat amount rows a payments)
    (finish : ∀ t, Memory b base t count.toNat rows →
      ∃ y, pay b.ctx b.p l count (UInt64.ofNat a.toNat) t = .ok () y) :
    ∃ y, Collect.cross b.ctx b.p l amount count base = .ok () y := by
  obtain ⟨t,hit,mem⟩ := CollectBudgetPass.complete h allowed
  obtain ⟨y,op⟩ := finish t mem
  exact ⟨y,by rw [split,CollectSequence.bind ((checked h base).mpr ⟨mode,rfl⟩),
    CollectSequence.bind hit];exact op⟩

end Program.CollectCross
