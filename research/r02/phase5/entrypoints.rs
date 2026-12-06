    pub fn research_enroll_surface(ctx: &mut Context<EnrollSurface>, terms: SurfaceTerms) -> Result<()> {
        require!(cfg!(feature = "local-durable-intents") && ctx.remaining_accounts()?.is_empty(), Fault::Profile);
        terms.validate()?;
        let s = &mut ctx.accounts.surface;
        s.lane = *ctx.accounts.lane.address();
        s.generation = 1;
        s.terms = terms;
        Ok(())
    }
    pub fn research_update_surface(ctx: &mut Context<UpdateSurface>, expected: u64, terms: SurfaceTerms) -> Result<()> {
        require!(cfg!(feature = "local-durable-intents") && ctx.remaining_accounts()?.is_empty(), Fault::Profile);
        terms.validate()?;
        let s = &mut ctx.accounts.surface;
        require!(s.generation == expected, Fault::MakerBinding);
        advance(&mut s.generation)?;
        s.terms = terms;
        Ok(())
    }
