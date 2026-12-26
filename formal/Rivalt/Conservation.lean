import Rivalt.Model

namespace Rivalt

structure Book where
  market : Market
  funds : Custody
  deriving Repr

def Book.ok (b : Book) : Prop := b.market.ok ∧ b.funds.ok b.market.resources

def Book.surplus (b : Book) : Int :=
  b.funds.vault - b.funds.active - b.funds.posted - b.funds.earmarked - b.market.resources

/-- Projection of authorized operations at one market. External injection crosses
the vault boundary. Internal posting never does. Reserves are inside resources.
Eligibility to use a particular bucket is a stronger, separate precondition. -/
inductive Change where
  | deposit | withdraw | postFee | collect | pay | inject | refund | writeOff
  | matched (signedLots price : Int)

def Change.enabled (op : Change) (b : Book) (x : Int) : Prop :=
  0 ≤ x ∧ match op with
  | .withdraw | .postFee | .collect => x ≤ b.funds.active
  | .pay | .refund => x ≤ b.market.resources
  | .matched _ _ => x = 0
  | _ => True

def Change.apply (op : Change) (b : Book) (x : Int) : Book :=
  let c := b.funds
  let m := b.market
  match op with
  | .deposit => ⟨m, { c with vault := c.vault + x, active := c.active + x }⟩
  | .withdraw => ⟨m, { c with vault := c.vault - x, active := c.active - x }⟩
  | .postFee => ⟨m, { c with active := c.active - x, posted := c.posted + x }⟩
  | .collect => ⟨{ m with claims := m.claims + x, resources := m.resources + x },
                  { c with active := c.active - x }⟩
  | .pay => ⟨{ m with claims := m.claims - x, resources := m.resources - x },
              { c with active := c.active + x }⟩
  | .inject => ⟨{ m with resources := m.resources + x, external := m.external + x },
                 { c with vault := c.vault + x }⟩
  | .refund => ⟨{ m with resources := m.resources - x, external := m.external - x },
                 { c with vault := c.vault - x }⟩
  | .writeOff => ⟨{ m with claims := m.claims + x, external := m.external - x }, c⟩
  | .matched q p => ⟨{ m with lots := m.lots + q + (-q),
                              claims := m.claims - q*p - (-q)*p }, c⟩

inductive Commit : Book → Book → Prop where
  | run (op : Change) (b : Book) (x : Int) (allowed : op.enabled b x) :
    Commit b (op.apply b x)

theorem journalStep {a b : Book} (ha : a.ok) (h : Commit a b) :
    b.ok ∧ b.surplus = a.surplus ∧ b.funds.earmarked = a.funds.earmarked := by
  cases h with
  | run op _ x allowed =>
    cases op <;>
      simp [Book.ok, Market.ok, Custody.ok, Book.surplus, Change.enabled,
            Change.apply, Int.neg_mul] at * <;> omega

theorem journalTrace {a b : Book} (ha : a.ok) (h : Trace Commit a b) :
    b.ok ∧ b.surplus = a.surplus ∧ b.funds.earmarked = a.funds.earmarked := by
  induction h with
  | start => exact ⟨ha, rfl, rfl⟩
  | commit _ next ih =>
    obtain ⟨ok, slack, other⟩ := journalStep ih.1 next
    exact ⟨ok, slack.trans ih.2.1, other.trans ih.2.2⟩

/-- (insurance, protocol, carry) in arrival order. -/
def feeStream : List Nat → Nat → Nat × Nat × Nat
  | [], r => (0, 0, r)
  | x :: xs, r =>
    let i := (x + r) / 4
    let tail := feeStream xs ((x + r) % 4)
    (i + tail.1, x - i + tail.2.1, tail.2.2)

theorem feeConservation (xs : List Nat) (r : Nat) (hr : r < 4) :
    let out := feeStream xs r
    out.1 + out.2.1 = xs.sum ∧ out.1 * 4 + out.2.2 = xs.sum + r ∧ out.2.2 < 4 := by
  induction xs generalizing r with
  | nil => simp [feeStream, hr]
  | cons x xs ih =>
    have tail := ih ((x+r)%4) (by omega)
    simp only [feeStream, List.sum_cons] at *
    omega

theorem finalDust {scale debt : Int} (hd : 0 < debt) (hf : debt < scale) :
    0 < scale - debt ∧ scale - debt < scale ∧ debt + (scale - debt) = scale ∧
    -debt + debt = 0 := by omega

end Rivalt
