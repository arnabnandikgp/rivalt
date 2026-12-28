import TickAccounting

namespace Program.TickReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage TickPath TickRule TickAgreement

/-! Conditional correspondence of the actual page and record updates
with the host's account list. This stops before the record revision,
membership event and any bank commit. -/
structure Input (s : SvmState) (ctx layout r cap : Ptr) (e : Env) (l rec : Raw)
    (xs : List Raw) (a b : Site) : Prop where
  context : Context e l rec xs a b cap
  program : TickDispatch.Input s ctx layout cap a b
  live : TickRecord.Live s ctx r rec a b
  generation : (s.readU64 (ctx+240+19)).toNat = TickRule.generation rec

variable {s t : SvmState} {ctx layout r cap : Ptr} {e : Env} {l rec : Raw}
    {xs : List Raw} {a b : Site}

theorem decision (h : Input s ctx layout r cap e l rec xs a b) :
    (∃ t, Tick.migrate ctx layout r s = .ok () t) ↔
      ∃ out, Venue.Tick.migrate e l rec xs a.x b.x false = some out := by
  rw [TickMigrate.decision h.program h.live,h.generation]
  constructor
  · rintro ⟨c,d,ok⟩
    exact ⟨_,(host h.context h.program.pair.pages).mpr ⟨c,d,ok,rfl⟩⟩
  · rintro ⟨out,op⟩
    obtain ⟨c,d,ok,_⟩ := (host h.context h.program.pair.pages).mp op
    exact ⟨c,d,ok⟩

theorem indexed (h : Input s ctx layout r cap e l rec xs a b)
    (op : Tick.migrate ctx layout r s = .ok () t) :
    ∃ out c d, Venue.Tick.migrate e l rec xs a.x b.x false = some out ∧
      RiskWire.lookup out.pages a.raw.account.key = some (source a b c d) ∧
      RiskWire.lookup out.pages b.raw.account.key = some (final a b c d) ∧
      (∀ k, k ≠ a.raw.account.key → k ≠ b.raw.account.key →
        RiskWire.lookup out.pages k = RiskWire.lookup xs k) ∧
      BytesAt t r (put rec.data 81 out.location) ∧
      TickMigrate.Post s t ctx r rec a b c d ∧
      TickTransit.accepts a b (generation rec) cap c d ∧
      TickAccounting.Balance a b c d (generation rec) cap := by
  obtain ⟨c,d,ok,post⟩ := TickMigrate.receipt h.program h.live op
  rw [h.generation] at ok
  have p := h.program.pair.pages
  have z := h.context
  refine ⟨change a b xs c d,c,d,(host z p).mpr ⟨c,d,ok,rfl⟩,
    TickProjection.origin z p c d,TickProjection.destination z p c d,TickProjection.other p xs c d,
    ?_,post,ok,TickAccounting.balance p z.old.size z.old.off z.dest.off z.record.link.quantity ok⟩
  unfold change
  split <;> exact post.record

theorem inactive {x y : Venue.Tick.Member} {orders : Bool} (h : Metadata l rec x y orders)
    (pending : orders = true → read rec.data 92 16 = 0)
    (flat : orders = false → x.q = 0 ∧ byte rec 81 = 0)
    (data : TickRecord.Record s ctx r rec)
    (member : BytesAt s (ctx+328) (if orders then 2 :: Creation.zeros 26 else Creation.zeros 27))
    (layout : Ptr) (e : Env) (xs : List Raw) :
    ∃ out t, Venue.Tick.migrate e l rec xs x y orders = some out ∧ out.pages = xs ∧ out.used = [] ∧
      Tick.migrate ctx layout r s = .ok () t ∧ StoreImage.Updated s t r (put rec.data 81 out.location) ∧
      t.stackSp = s.stackSp := by
  obtain ⟨t,op,post,level⟩ := TickRecord.inactive data orders member layout
  exact ⟨_,t,TickRule.inactive h pending flat e xs,rfl,rfl,op,post,level⟩

end Program.TickReceipt
