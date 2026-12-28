import CollectSweep

namespace Program.CollectBits
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask

/-! Pool and margin writes leave the count and lookup mask untouched.
Only the search itself sets a bit. Replacing data preserves all keys. -/
def Same (s t : SvmState) (ctx : Ptr) :=
  t.readU64 (ctx+24) = s.readU64 (ctx+24) ∧ t.readU64 (ctx+32) = s.readU64 (ctx+32)

variable {s t : SvmState} {ctx a r l p seq : Ptr} {m : Raw} {i : Nat} {st : Cross.Stage}
    {x : Row} {domain account : Key} {total prior : Nat} {f : Custody.State}

theorem read {s t : SvmState} (ctx : Ptr) (hi : ctx.toNat+40 ≤ 2^64)
    (keep : ∀ j : Ptr, ctx.toNat+24 ≤ j.toNat → j.toNat < ctx.toNat+40 → t.mem j = s.mem j) :
    Same s t ctx := by
  have first : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k := 24) (by omega)
  have last : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  constructor <;> exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep j (by omega) (by omega))

theorem free (h : Free s a r st i x) (gap : ctx.toNat+160 ≤ r.toNat)
    (op : CollectPair.source s ctx a r l i = .ok () t) : Same s t ctx := by
  obtain ⟨u,run,write,_⟩ := CollectPair.free h ctx l
  rw [op] at run
  cases run
  have lo := h.sep
  have hi := h.margin.fits
  exact read ctx (by omega) (fun j _ lt => write.frame j (by unfold inSpanNat;omega))

theorem paid (h : CollectApply.Applied s t ctx a r l p seq m i domain account x total prior f)
    (gap : ctx.toNat+160 ≤ r.toNat) (sep : r.toNat+80 ≤ a.toNat)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (pos : CollectQuote.Layout ctx r l p) :
    Same s t ctx := by
  obtain ⟨u,receipt,out⟩ := h.effects
  obtain ⟨v,eff,stable⟩ := receipt.changes
  obtain ⟨w,pending,posted⟩ := eff.history
  obtain ⟨_,b,c,d⟩ := pos
  apply read ctx (by omega)
  intro j ge lt
  exact (out.frame j (by unfold inSpanNat;omega)).trans ((stable _ (by omega)).trans
    ((posted.keep _ (by omega)).trans (pending.keep j (by omega) (by omega) (by omega) (by omega))))

theorem keys {xs ys : List Raw} (same : xs.map (·.account.key) = ys.map (·.account.key))
    {bits : Ptr} {used : List Key} (h : Tracked bits xs used) : Tracked bits ys used := by
  intro j
  rw [h]
  have eq := congrArg (fun ks : List Key => ks[j]?) same
  simp only [List.getElem?_map] at eq
  cases a : xs[j]? <;> cases b : ys[j]? <;> simp [a,b] at eq ⊢
  rw [eq]

theorem replaced (xs : List Raw) (k : Key) (data : Bytes) :
    (xs.map (fun a => if a.account.key == k then {a with data} else a)).map (·.account.key) =
      xs.map (·.account.key) := by
  rw [List.map_map]
  apply List.map_congr_left
  intro a _
  simp only [Function.comp_apply]
  split <;> rfl

end Program.CollectBits
